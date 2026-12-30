import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../services/intercom_service.dart';
import '../services/settings_service.dart';
import 'settings_sheet.dart';

class IntercomHomeScreen extends StatefulWidget {
  const IntercomHomeScreen({
    super.key,
    this.settingsService,
    this.intercomService,
  });

  final SettingsService? settingsService;
  final IntercomService? intercomService;

  @override
  State<IntercomHomeScreen> createState() => _IntercomHomeScreenState();
}

class _IntercomHomeScreenState extends State<IntercomHomeScreen> {
  late final SettingsService _settingsService;
  late final IntercomService _service;
  late final bool _ownsService;
  final TextEditingController _codeController = TextEditingController();

  late IntercomSettings _settings;

  @override
  void initState() {
    super.initState();
    _settingsService = widget.settingsService ?? SettingsService();
    _settings = _settingsService.defaults;
    if (widget.intercomService != null) {
      _service = widget.intercomService!;
      _ownsService = false;
    } else {
      _service = IntercomService();
      _ownsService = true;
    }
    _service.addListener(_onServiceUpdate);
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final loaded = await _settingsService.load();
    if (mounted) {
      setState(() => _settings = loaded);
    }
  }

  void _onServiceUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceUpdate);
    if (_ownsService) _service.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _openSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141A22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SettingsSheet(
        initialSettings: _settings,
        intercomService: _service,
        onSave: (updated) async {
          await _settingsService.save(updated);
          if (mounted) setState(() => _settings = updated);
        },
      ),
    );
  }

  bool _ensureServerConfigured() {
    if (_settings.tokenEndpoint.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Set your HTTPS Token Server URL in Settings first.'),
        ),
      );
      _openSettings();
      return false;
    }
    return true;
  }

  void _createRide() {
    if (!_ensureServerConfigured()) return;
    final code = (1000 + Random.secure().nextInt(9000)).toString();
    _codeController.text = code;
    _service.joinRide(rideCode: code, settings: _settings);
  }

  void _joinEnteredRide() {
    if (!_ensureServerConfigured()) return;
    final code = _codeController.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(code)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a 4-digit Ride Code')),
      );
      return;
    }
    _service.joinRide(rideCode: code, settings: _settings);
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copied Ride Code $code')),
    );
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) return '$hours:$minutes:$seconds';
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final inRide = _service.state == IntercomState.connected ||
        _service.state == IntercomState.reconnecting;

    final scaffold = Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          inRide ? _formatDuration(_service.elapsed) : '',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 18,
            color: Colors.white70,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: inRide ? null : _openSettings,
            icon: const Icon(Icons.settings, size: 28),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: inRide ? _buildActiveRide() : _buildJoinView(),
        ),
      ),
    );

    if (!kIsWeb && Platform.isAndroid) {
      return WithForegroundTask(child: scaffold);
    }
    return scaffold;
  }

  Widget _buildJoinView() {
    final isConnecting = _service.state == IntercomState.connecting;
    final serverConfigured = _settings.tokenEndpoint.isNotEmpty;

    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.headset_mic_rounded,
              size: 56,
              color: Color(0xFF00E676),
            ),
            const SizedBox(height: 16),
            const Text(
              'RIDER INTERCOM',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Pair each Bluetooth helmet headset to its phone, then share a 4-digit code.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 15),
            ),
            if (!serverConfigured) ...[
              const SizedBox(height: 18),
              ActionChip(
                avatar: const Icon(Icons.warning_amber_rounded, color: Colors.amber),
                label: const Text('Tap to configure Token Server URL'),
                backgroundColor: const Color(0xFF282112),
                side: const BorderSide(color: Colors.amber),
                onPressed: _openSettings,
              ),
            ],
            const SizedBox(height: 36),
            SizedBox(
              height: 76,
              child: FilledButton(
                onPressed: isConnecting ? null : _createRide,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF00E676),
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: isConnecting
                    ? const CircularProgressIndicator(color: Colors.black)
                    : const Text(
                        'CREATE RIDE',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 28),
            TextField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 4,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.bold,
                letterSpacing: 14,
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '0000',
                filled: true,
                fillColor: const Color(0xFF171E26),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 72,
              child: OutlinedButton(
                onPressed: isConnecting ? null : _joinEnteredRide,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.white38, width: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: const Text(
                  'JOIN WITH CODE',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _settings.highwayWindFilter
                  ? 'Mode: Highway Wind Filter ON • ${_settings.riderName}'
                  : 'Mode: City (Standard) • ${_settings.riderName}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white38, fontSize: 13),
            ),
            if (_service.errorMessage != null) ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF33181B),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _service.errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActiveRide() {
    final reconnecting = _service.state == IntercomState.reconnecting;
    final peer = _service.remoteRiderName ?? 'RIDER 2';
    final statusColor = reconnecting
        ? Colors.amber
        : _service.remoteSpeaking
            ? const Color(0xFF00E676)
            : _service.remoteCount == 0
                ? Colors.white54
                : Colors.white;
    final statusText = reconnecting
        ? 'RECONNECTING...'
        : _service.remoteCount == 0
            ? 'WAITING FOR RIDER 2'
            : _service.remoteSpeaking
                ? '${peer.toUpperCase()} SPEAKING'
                : 'CONNECTED • ${peer.toUpperCase()}';

    final code = _service.activeCode ?? '----';

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          children: [
            const Text(
              'RIDE CODE',
              style: TextStyle(color: Colors.white54, letterSpacing: 2),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  code,
                  style: const TextStyle(
                    fontSize: 52,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 12,
                  ),
                ),
                IconButton(
                  tooltip: 'Copy Ride Code',
                  onPressed: () => _copyCode(code),
                  icon: const Icon(Icons.copy_rounded, color: Colors.white54),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              statusText,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: statusColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            ChoiceChip(
              avatar: Icon(
                _service.speakerOutput
                    ? Icons.volume_up_rounded
                    : Icons.bluetooth_audio_rounded,
                size: 20,
              ),
              label: Text(
                _service.speakerOutput ? 'Phone Speaker' : 'Bluetooth Helmet',
                style: const TextStyle(fontSize: 15),
              ),
              selected: !_service.speakerOutput,
              onSelected: (_) => _service.toggleSpeakerOutput(),
            ),
          ],
        ),
        SizedBox(
          height: 220,
          child: ElevatedButton.icon(
            onPressed: _service.toggleMute,
            icon: Icon(
              _service.isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
              size: 64,
            ),
            label: Text(
              _service.isMuted
                  ? 'MUTED'
                  : _service.localSpeaking
                      ? 'TALKING...'
                      : 'MIC LIVE',
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _service.isMuted
                  ? const Color(0xFF3A1F24)
                  : const Color(0xFF00C853),
              foregroundColor: _service.isMuted ? Colors.redAccent : Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(32),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 76,
          child: OutlinedButton(
            onPressed: () => _service.leaveRide(),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.redAccent,
              side: const BorderSide(color: Colors.redAccent, width: 2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: const Text(
              'END RIDE',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }
}
