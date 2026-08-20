import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'audio/music.dart';
import 'audio/voice.dart';
import 'models/content.dart';
import 'models/progress.dart';
import 'screens/avatar_screen.dart';
import 'screens/map_screen.dart';
import 'theme.dart';

/// Chapter order is the curriculum order (§4): the lines and shapes that are
/// preparation for letters, a colouring breather, then the capitals, the
/// lowercase letters that are harder than they look, the digits, and finally
/// writing them in pairs all the way to a hundred. One list, one continuous
/// path.
///
/// Colouring sits second on purpose. It is the only chapter with no right
/// answer, and a child who has just spent twenty lessons being told which way
/// a line goes has earned somewhere the machine has no opinion.
/// Ordered by *band*, so difficulty climbs monotonically and each band's two
/// chapters sit together. That grouping is what makes a level test mean
/// something: it arrives at the boundary where a Nursery child becomes an LKG
/// one, and it asks about both chapters of the band at once — including the
/// one they finished weeks ago, which is retention no chapter test can see.
const kContentPacks = [
  // Nursery
  'assets/content/nursery_en_in.json',
  'assets/content/colouring_en_in.json',
  'assets/content/level_nursery_en_in.json',
  // LKG
  'assets/content/alphabet_en_in.json',
  'assets/content/numbers_digits_en_in.json',
  'assets/content/level_lkg_en_in.json',
  // UKG
  'assets/content/lowercase_en_in.json',
  'assets/content/numbers_counting_en_in.json',
  'assets/content/level_ukg_en_in.json',
  // Class 1
  'assets/content/words_class1_en_in.json',
  'assets/content/maths_class1_en_in.json',
  'assets/content/level_class1_en_in.json',
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  final state = await AppState.load();
  final curriculum = await Curriculum.load(kContentPacks);

  // The music is built before the voice because the voice ducks it. Wiring it
  // the other way round would mean a prompt competing with the theme for a
  // four-year-old's attention, and the prompt is the instruction (§2).
  final music = BundledMusic(enabled: state.musicOn);

  runApp(RekhaApp(
    state: state,
    curriculum: curriculum,
    voice: BundledVoice(music: music),
    music: music,
  ));
}

class RekhaApp extends StatefulWidget {
  const RekhaApp({
    super.key,
    required this.state,
    required this.curriculum,
    required this.voice,
    required this.music,
  });

  final AppState state;
  final Curriculum curriculum;
  final Voice voice;
  final Music music;

  @override
  State<RekhaApp> createState() => _RekhaAppState();
}

class _RekhaAppState extends State<RekhaApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.music.startTheme();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Music stops when the app leaves the foreground and starts again when it
  /// comes back. A tablet handed to a sibling should not keep singing from
  /// inside the app switcher.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        widget.music.startTheme();
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        widget.music.stopTheme();
    }
  }

  @override
  Widget build(BuildContext context) {
    return VoiceScope(
      voice: widget.voice,
      child: MusicScope(
        music: widget.music,
        child: AppScope(
          state: widget.state,
          child: MaterialApp(
            title: 'Rekha',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(),
            home: _Root(curriculum: widget.curriculum),
          ),
        ),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root({required this.curriculum});

  final Curriculum curriculum;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // No text-gated onboarding (§2): a pre-literate child picks an animal and
    // is straight into a lesson. There is no account, no email, no typing.
    if (state.avatar == null) return const AvatarScreen();
    return MapScreen(curriculum: curriculum);
  }
}
