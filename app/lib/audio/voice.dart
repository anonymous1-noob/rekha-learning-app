import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';

import 'music.dart';

/// Everything the child hears.
///
/// §2 says the child surface must never require reading, and a three-year-old
/// cannot read "Slant down, slant down, then across". Every prompt is spoken.
///
/// Clips are addressed by *what they say* — a content id — not by a file path,
/// so replacing the stand-in text-to-speech with recorded human voice-over is a
/// matter of replacing files. Nothing above this layer changes.
class VoiceClip {
  const VoiceClip.prompt(String id) : this._('prompt', id);
  const VoiceClip.title(String id) : this._('title', id);
  const VoiceClip.ui(String id) : this._('ui', id);

  const VoiceClip._(this.kind, this.id);

  final String kind;
  final String id;

  /// Where the clip lives in the bundle, as the asset manifest spells it.
  String assetKey(String locale) => 'assets/audio/$locale/$kind/$id.m4a';

  @override
  bool operator ==(Object other) =>
      other is VoiceClip && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);

  @override
  String toString() => '$kind/$id';
}

abstract class Voice {
  /// Say a line, interrupting whatever is playing. A child who taps the
  /// replay button twice should hear the prompt twice, not hear it doubled.
  Future<void> speak(VoiceClip clip);

  Future<void> stop();

  void dispose();
}

/// Plays clips bundled with the app.
///
/// Pre-rendered rather than synthesised at runtime: the app works with the
/// radio off, the voice is identical on every device and OS version, and
/// there is no wait before a child hears what to do.
class BundledVoice implements Voice {
  BundledVoice({this.locale = 'en-IN', this.music});

  final String locale;

  /// Ducked under every spoken line. The prompt is the instruction (§2), so
  /// nothing may be allowed to sit on top of it — least of all decoration
  /// this app added for atmosphere.
  final Music? music;

  final AudioPlayer _player = AudioPlayer(playerId: 'rekha.voice');
  StreamSubscription<void>? _completed;

  /// Production swallows playback failures on purpose; tests need to see
  /// them, otherwise "the app made no sound" and "the app is fine" look
  /// identical from the outside.
  @visibleForTesting
  Object? lastError;

  @visibleForTesting
  AudioPlayer get debugPlayer => _player;

  @override
  Future<void> speak(VoiceClip clip) async {
    try {
      await _player.stop();
      await music?.duck();
      // AssetSource is resolved under `assets/`, which assetKey already includes.
      await _player.play(
        AssetSource(clip.assetKey(locale).substring('assets/'.length)),
      );
      // Bring the music back when the line ends, not on a timer: clip lengths
      // vary from "Go!" to a full sentence of stroke instructions.
      await _completed?.cancel();
      _completed = _player.onPlayerComplete.listen((_) => music?.unduck());
      lastError = null;
    } catch (e) {
      await music?.unduck();
      // A missing or unplayable clip must never interrupt a lesson. Silence
      // is a bad experience; a crash mid-letter is a much worse one.
      lastError = e;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {/* nothing to stop */}
    await music?.unduck();
  }

  @override
  void dispose() {
    _completed?.cancel();
    _player.dispose();
  }
}

/// Says nothing, remembers everything. For tests, and for any surface that
/// should stay silent.
class SilentVoice implements Voice {
  final List<VoiceClip> spoken = [];

  @override
  Future<void> speak(VoiceClip clip) async => spoken.add(clip);

  @override
  Future<void> stop() async {}

  @override
  void dispose() {}
}

class VoiceScope extends InheritedWidget {
  const VoiceScope({super.key, required this.voice, required super.child});

  final Voice voice;

  static Voice of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<VoiceScope>();
    assert(scope != null, 'VoiceScope missing above this widget');
    return scope!.voice;
  }

  @override
  bool updateShouldNotify(VoiceScope old) => old.voice != voice;
}
