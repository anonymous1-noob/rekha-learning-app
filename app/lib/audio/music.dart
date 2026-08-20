import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';

/// Everything the child hears that is not a word.
///
/// Music is separate from [Voice] on purpose. The two have opposite rules: a
/// prompt must interrupt whatever is playing and be heard in full, while the
/// theme must never interrupt anything and must never be the reason a child
/// misses an instruction. Keeping them on separate players is what makes
/// ducking — dropping the music under a spoken line — a two-line operation
/// rather than a scheduling problem.
abstract class Music {
  /// Start the background loop, if music is enabled. Idempotent.
  Future<void> startTheme();

  Future<void> stopTheme();

  /// The completion jingle. Plays over the theme rather than replacing it.
  Future<void> fanfare();

  /// Drop the theme under a spoken line, and bring it back after.
  Future<void> duck();
  Future<void> unduck();

  /// Off by parental choice (§13). Persisted by the caller, not here.
  bool get enabled;
  Future<void> setEnabled(bool value);

  void dispose();
}

/// Plays the two bundled music assets.
class BundledMusic implements Music {
  BundledMusic({bool enabled = true}) : _enabled = enabled;

  static const themeAsset = 'audio/music/theme.m4a';
  static const fanfareAsset = 'audio/music/well_done.m4a';

  /// Quiet enough to sit under a four-year-old's attention rather than
  /// compete with it. The theme is company, not content.
  static const double themeVolume = 0.34;

  /// What the theme drops to while a prompt is spoken. Not zero: silence
  /// draws more attention than a murmur does.
  static const double duckedVolume = 0.10;

  final AudioPlayer _theme = AudioPlayer(playerId: 'rekha.music.theme');
  final AudioPlayer _sfx = AudioPlayer(playerId: 'rekha.music.sfx');

  bool _enabled;
  bool _themeRunning = false;

  @visibleForTesting
  Object? lastError;

  @override
  bool get enabled => _enabled;

  @override
  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    if (value) {
      await startTheme();
    } else {
      await stopTheme();
    }
  }

  @override
  Future<void> startTheme() async {
    if (!_enabled || _themeRunning) return;
    try {
      _themeRunning = true;
      await _theme.setReleaseMode(ReleaseMode.loop);
      await _theme.setVolume(themeVolume);
      await _theme.play(AssetSource(themeAsset));
      lastError = null;
    } catch (e) {
      // Music failing must never be the reason a lesson does not open.
      _themeRunning = false;
      lastError = e;
    }
  }

  @override
  Future<void> stopTheme() async {
    _themeRunning = false;
    try {
      await _theme.stop();
    } catch (_) {/* nothing to stop */}
  }

  @override
  Future<void> fanfare() async {
    if (!_enabled) return;
    try {
      await _sfx.stop();
      await _sfx.setVolume(0.85);
      await _sfx.play(AssetSource(fanfareAsset));
      lastError = null;
    } catch (e) {
      lastError = e;
    }
  }

  @override
  Future<void> duck() async {
    if (!_enabled || !_themeRunning) return;
    try {
      await _theme.setVolume(duckedVolume);
    } catch (_) {/* volume is best-effort */}
  }

  @override
  Future<void> unduck() async {
    if (!_enabled || !_themeRunning) return;
    try {
      await _theme.setVolume(themeVolume);
    } catch (_) {/* volume is best-effort */}
  }

  @override
  void dispose() {
    _theme.dispose();
    _sfx.dispose();
  }
}

/// Silent, but remembers what it was asked to play — so a test can assert the
/// jingle fired without a device that makes noise.
class SilentMusic implements Music {
  final List<String> events = [];
  bool _enabled = true;

  @override
  bool get enabled => _enabled;

  @override
  Future<void> setEnabled(bool value) async {
    _enabled = value;
    events.add(value ? 'enabled' : 'disabled');
  }

  @override
  Future<void> startTheme() async => events.add('theme.start');

  @override
  Future<void> stopTheme() async => events.add('theme.stop');

  @override
  Future<void> fanfare() async => events.add('fanfare');

  @override
  Future<void> duck() async => events.add('duck');

  @override
  Future<void> unduck() async => events.add('unduck');

  @override
  void dispose() {}
}

class MusicScope extends InheritedWidget {
  const MusicScope({super.key, required this.music, required super.child});

  final Music music;

  static Music of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MusicScope>();
    assert(scope != null, 'MusicScope missing above this widget');
    return scope!.music;
  }

  @override
  bool updateShouldNotify(MusicScope old) => old.music != music;
}
