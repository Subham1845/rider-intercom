import 'package:shared_preferences/shared_preferences.dart';

class IntercomSettings {
  const IntercomSettings({
    required this.serverUrl,
    required this.appKey,
    required this.riderName,
    required this.highwayWindFilter,
  });

  final String serverUrl;
  final String appKey;
  final String riderName;
  final bool highwayWindFilter;

  String get normalizedBaseUrl {
    var trimmed = serverUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.endsWith('/token')) {
      trimmed = trimmed.substring(0, trimmed.length - '/token'.length);
    }
    return trimmed;
  }

  String get tokenEndpoint {
    final base = normalizedBaseUrl;
    if (base.isEmpty) return '';
    return '$base/token';
  }

  String get healthEndpoint {
    final base = normalizedBaseUrl;
    if (base.isEmpty) return '';
    return '$base/health';
  }

  IntercomSettings copyWith({
    String? serverUrl,
    String? appKey,
    String? riderName,
    bool? highwayWindFilter,
  }) {
    return IntercomSettings(
      serverUrl: serverUrl ?? this.serverUrl,
      appKey: appKey ?? this.appKey,
      riderName: riderName ?? this.riderName,
      highwayWindFilter: highwayWindFilter ?? this.highwayWindFilter,
    );
  }
}

class SettingsService {
  static const _kServerUrl = 'intercom_server_url';
  static const _kAppKey = 'intercom_app_key';
  static const _kRiderName = 'intercom_rider_name';
  static const _kHighwayWindFilter = 'intercom_highway_wind_filter';

  // Optional compile-time defaults via:
  // --dart-define=TOKEN_SERVER_URL=https://... --dart-define=APP_KEY=...
  static const String _compileTimeServerUrl =
      String.fromEnvironment('TOKEN_SERVER_URL', defaultValue: '');
  static const String _compileTimeAppKey =
      String.fromEnvironment('APP_KEY', defaultValue: '');

  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  IntercomSettings get defaults => const IntercomSettings(
        serverUrl: _compileTimeServerUrl,
        appKey: _compileTimeAppKey,
        riderName: 'Rider',
        highwayWindFilter: true,
      );

  Future<IntercomSettings> load() async {
    try {
      final serverUrl = await _prefs.getString(_kServerUrl);
      final appKey = await _prefs.getString(_kAppKey);
      final riderName = await _prefs.getString(_kRiderName);
      final highwayWindFilter = await _prefs.getBool(_kHighwayWindFilter);

      return IntercomSettings(
        serverUrl: (serverUrl != null && serverUrl.trim().isNotEmpty)
            ? serverUrl
            : _compileTimeServerUrl,
        appKey: (appKey != null && appKey.trim().isNotEmpty)
            ? appKey
            : _compileTimeAppKey,
        riderName: (riderName != null && riderName.trim().isNotEmpty)
            ? riderName.trim()
            : 'Rider',
        highwayWindFilter: highwayWindFilter ?? true,
      );
    } catch (_) {
      return defaults;
    }
  }

  Future<void> save(IntercomSettings settings) async {
    await _prefs.setString(_kServerUrl, settings.normalizedBaseUrl);
    await _prefs.setString(_kAppKey, settings.appKey.trim());
    await _prefs.setString(
      _kRiderName,
      settings.riderName.trim().isEmpty ? 'Rider' : settings.riderName.trim(),
    );
    await _prefs.setBool(_kHighwayWindFilter, settings.highwayWindFilter);
  }
}
