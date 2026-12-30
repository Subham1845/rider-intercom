import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';

import 'settings_service.dart';

enum IntercomState { idle, connecting, connected, reconnecting, error }

@pragma('vm:entry-point')
void startIntercomServiceCallback() {
  FlutterForegroundTask.setTaskHandler(_KeepAliveTaskHandler());
}

class _KeepAliveTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

class IntercomService extends ChangeNotifier {
  IntercomState state = IntercomState.idle;
  String? activeCode;
  String? errorMessage;
  String? remoteRiderName;
  bool isMuted = false;
  bool speakerOutput = false;
  bool remoteSpeaking = false;
  bool localSpeaking = false;
  int remoteCount = 0;
  Duration elapsed = Duration.zero;

  Room? _room;
  EventsListener<RoomEvent>? _listener;
  Timer? _clockTimer;
  DateTime? _connectedAt;

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  static void initForegroundService() {
    if (!_isAndroid) return;
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'rider_intercom_channel',
        channelName: 'Rider Intercom',
        channelDescription:
            'Keeps helmet intercom voice chat alive when the screen is locked.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  static Future<bool> isIgnoringBatteryOptimizations() async {
    if (!_isAndroid) return true;
    try {
      return await FlutterForegroundTask.isIgnoringBatteryOptimizations;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openBatteryOptimizationSettings() async {
    if (!_isAndroid) return;
    await FlutterForegroundTask.openIgnoreBatteryOptimizationSettings();
  }

  Future<({bool ok, String message})> checkServerHealth(
    IntercomSettings settings,
  ) async {
    final healthUrl = settings.healthEndpoint;
    if (healthUrl.isEmpty) {
      return (ok: false, message: 'Enter a token server URL first.');
    }
    final uri = Uri.tryParse(healthUrl);
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
      return (ok: false, message: 'URL must start with https:// (or http:// for LAN).');
    }

    final sw = Stopwatch()..start();
    try {
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      sw.stop();
      if (resp.statusCode == 200) {
        return (ok: true, message: 'Server reachable (${sw.elapsedMilliseconds} ms).');
      }
      return (ok: false, message: 'Server returned HTTP ${resp.statusCode}.');
    } catch (e) {
      return (ok: false, message: 'Cannot reach server: $e');
    }
  }

  Future<bool> _ensurePermissions() async {
    // Request RECORD_AUDIO before launching an Android 14+ microphone FGS.
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      errorMessage = mic.isPermanentlyDenied
          ? 'Microphone permission denied permanently. Enable it in Settings.'
          : 'Microphone permission is required for intercom voice chat.';
      return false;
    }

    if (_isAndroid) {
      await Permission.bluetoothConnect.request();
      await Permission.notification.request();
    }
    return true;
  }

  void _syncRemoteState(Room room) {
    final remotes = room.remoteParticipants.values.toList();
    remoteCount = remotes.length;
    if (remotes.isEmpty) {
      remoteRiderName = null;
      remoteSpeaking = false;
    } else {
      final name = remotes.first.name.trim();
      remoteRiderName = name.isNotEmpty ? name : 'Rider 2';
    }
  }

  void _startClock() {
    _clockTimer?.cancel();
    _connectedAt = DateTime.now();
    elapsed = Duration.zero;
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final start = _connectedAt;
      if (start == null) return;
      elapsed = DateTime.now().difference(start);
      notifyListeners();
    });
  }

  void _stopClock() {
    _clockTimer?.cancel();
    _clockTimer = null;
    _connectedAt = null;
    elapsed = Duration.zero;
  }

  Future<void> joinRide({
    required String rideCode,
    required IntercomSettings settings,
  }) async {
    if (state == IntercomState.connecting || state == IntercomState.connected) {
      return;
    }

    final tokenUrl = settings.tokenEndpoint;
    if (tokenUrl.isEmpty) {
      errorMessage = 'Configure your Token Server URL in Settings first.';
      state = IntercomState.error;
      notifyListeners();
      return;
    }

    errorMessage = null;
    state = IntercomState.connecting;
    activeCode = rideCode;
    notifyListeners();

    try {
      final permitted = await _ensurePermissions();
      if (!permitted) {
        state = IntercomState.error;
        activeCode = null;
        notifyListeners();
        return;
      }

      if (_isAndroid && !(await FlutterForegroundTask.isRunningService)) {
        await FlutterForegroundTask.startService(
          serviceId: 404,
          serviceTypes: const [ForegroundServiceTypes.microphone],
          notificationTitle: 'Intercom Live — Ride $rideCode',
          notificationText: 'Connected over mobile data. Tap to return.',
          callback: startIntercomServiceCallback,
        );
      }

      final headers = <String, String>{
        'Content-Type': 'application/json',
        if (settings.appKey.trim().isNotEmpty)
          'X-App-Key': settings.appKey.trim(),
      };

      final resp = await http
          .post(
            Uri.parse(tokenUrl),
            headers: headers,
            body: jsonEncode({
              'rideCode': rideCode,
              'riderName': settings.riderName.trim().isEmpty
                  ? 'Rider'
                  : settings.riderName.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (resp.statusCode != 200) {
        String detail = 'HTTP ${resp.statusCode}';
        try {
          final errJson = jsonDecode(resp.body) as Map<String, dynamic>;
          if (errJson['error'] is String) {
            detail = errJson['error'] as String;
          }
        } catch (_) {}
        throw Exception('Token server error: $detail');
      }

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final url = data['url'] as String;
      final token = data['token'] as String;

      final room = Room(
        roomOptions: RoomOptions(
          defaultAudioCaptureOptions: AudioCaptureOptions(
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true,
            highPassFilter: settings.highwayWindFilter,
            voiceIsolation: settings.highwayWindFilter,
            stopAudioCaptureOnMute: false,
          ),
          defaultAudioPublishOptions: const AudioPublishOptions(dtx: true),
        ),
      );

      _room = room;
      _listener = room.createListener()
        ..on<RoomResumingEvent>((_) {
          state = IntercomState.reconnecting;
          notifyListeners();
        })
        ..on<RoomReconnectingEvent>((_) {
          state = IntercomState.reconnecting;
          notifyListeners();
        })
        ..on<RoomReconnectedEvent>((_) {
          state = IntercomState.connected;
          _syncRemoteState(room);
          notifyListeners();
        })
        ..on<RoomDisconnectedEvent>((_) {
          if (state != IntercomState.idle && state != IntercomState.error) {
            unawaited(leaveRide());
          }
        })
        ..on<ParticipantConnectedEvent>((_) {
          _syncRemoteState(room);
          notifyListeners();
        })
        ..on<ParticipantDisconnectedEvent>((_) {
          _syncRemoteState(room);
          notifyListeners();
        })
        ..on<ActiveSpeakersChangedEvent>((event) {
          remoteSpeaking = event.speakers.any((p) => p is RemoteParticipant);
          localSpeaking = event.speakers.any((p) => p is LocalParticipant);
          notifyListeners();
        });

      await room.connect(url, token);
      // Route audio to Bluetooth helmet headset (not phone speakerphone).
      speakerOutput = false;
      await AudioManager.instance.setSpeakerOutputPreferred(false);
      await room.localParticipant?.setMicrophoneEnabled(true);

      isMuted = false;
      _syncRemoteState(room);
      state = IntercomState.connected;
      _startClock();
      notifyListeners();
    } catch (e) {
      errorMessage = e.toString().replaceFirst('Exception: ', '');
      await leaveRide(keepError: true);
    }
  }

  Future<void> toggleMute() async {
    final local = _room?.localParticipant;
    if (local == null) return;
    isMuted = !isMuted;
    await local.setMicrophoneEnabled(!isMuted);
    if (isMuted) localSpeaking = false;
    notifyListeners();
  }

  Future<void> toggleSpeakerOutput() async {
    speakerOutput = !speakerOutput;
    await AudioManager.instance.setSpeakerOutputPreferred(speakerOutput);
    notifyListeners();
  }

  Future<void> leaveRide({bool keepError = false}) async {
    _stopClock();
    state = keepError ? IntercomState.error : IntercomState.idle;
    activeCode = keepError ? activeCode : null;
    remoteRiderName = null;
    isMuted = false;
    speakerOutput = false;
    remoteSpeaking = false;
    localSpeaking = false;
    remoteCount = 0;

    final listener = _listener;
    final room = _room;
    _listener = null;
    _room = null;

    await listener?.dispose();
    await room?.disconnect();
    await room?.dispose();

    if (_isAndroid) {
      try {
        if (await FlutterForegroundTask.isRunningService) {
          await FlutterForegroundTask.stopService();
        }
      } catch (_) {}
    }

    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(leaveRide());
    super.dispose();
  }
}
