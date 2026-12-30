import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/intercom_service.dart';
import '../services/settings_service.dart';

class SettingsSheet extends StatefulWidget {
  const SettingsSheet({
    super.key,
    required this.initialSettings,
    required this.intercomService,
    required this.onSave,
  });

  final IntercomSettings initialSettings;
  final IntercomService intercomService;
  final Future<void> Function(IntercomSettings updated) onSave;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _appKeyCtrl;
  late final TextEditingController _nameCtrl;
  late bool _highwayWindFilter;

  bool _testing = false;
  bool? _testOk;
  String? _testMessage;
  bool _batteryExempt = false;

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.initialSettings.serverUrl);
    _appKeyCtrl = TextEditingController(text: widget.initialSettings.appKey);
    _nameCtrl = TextEditingController(text: widget.initialSettings.riderName);
    _highwayWindFilter = widget.initialSettings.highwayWindFilter;
    _refreshBatteryStatus();
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _appKeyCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshBatteryStatus() async {
    if (!_isAndroid) return;
    final exempt = await IntercomService.isIgnoringBatteryOptimizations();
    if (mounted) setState(() => _batteryExempt = exempt);
  }

  IntercomSettings _buildCurrent() {
    return IntercomSettings(
      serverUrl: _urlCtrl.text,
      appKey: _appKeyCtrl.text,
      riderName: _nameCtrl.text,
      highwayWindFilter: _highwayWindFilter,
    );
  }

  Future<void> _runHealthCheck() async {
    setState(() {
      _testing = true;
      _testOk = null;
      _testMessage = null;
    });
    final res = await widget.intercomService.checkServerHealth(_buildCurrent());
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testOk = res.ok;
      _testMessage = res.message;
    });
  }

  Future<void> _saveAndClose() async {
    await widget.onSave(_buildCurrent());
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Intercom Settings',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Token Server URL',
                hintText: 'https://your-service.onrender.com',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _appKeyCtrl,
              obscureText: true,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Shared App Key (optional)',
                hintText: 'Must match APP_SECRET on server',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              maxLength: 24,
              decoration: const InputDecoration(
                labelText: 'Your Rider Name',
                hintText: 'e.g. Lead / Sweep / Alex',
                border: OutlineInputBorder(),
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Highway Wind Filter'),
              subtitle: const Text(
                'Enables high-pass filter & voice isolation (applies on next ride)',
              ),
              value: _highwayWindFilter,
              onChanged: (v) => setState(() => _highwayWindFilter = v),
            ),
            if (_isAndroid) ...[
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _batteryExempt ? Icons.verified_user : Icons.battery_alert,
                  color: _batteryExempt ? const Color(0xFF00E676) : Colors.amber,
                ),
                title: const Text('Background Battery Protection'),
                subtitle: Text(
                  _batteryExempt
                      ? 'Unrestricted — less likely to sleep in jacket pocket.'
                      : 'Tap to exempt this app so OEM power savers keep audio live.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await IntercomService.openBatteryOptimizationSettings();
                  await Future<void>.delayed(const Duration(seconds: 1));
                  await _refreshBatteryStatus();
                },
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _testing ? null : _runHealthCheck,
              icon: _testing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.wifi_tethering),
              label: const Text('Test Server Connection'),
            ),
            if (_testMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                _testMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _testOk == true
                      ? const Color(0xFF00E676)
                      : Colors.redAccent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: _saveAndClose,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF00E676),
                  foregroundColor: Colors.black,
                ),
                child: const Text(
                  'SAVE SETTINGS',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
