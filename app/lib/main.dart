import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'audio/voice.dart';
import 'models/content.dart';
import 'models/progress.dart';
import 'screens/avatar_screen.dart';
import 'screens/map_screen.dart';
import 'theme.dart';

/// Chapter order is the curriculum order (§4): the lines and shapes that are
/// preparation for letters, then the letters, then the digits, then writing
/// them in pairs all the way to a hundred. One list, one continuous path.
const kContentPacks = [
  'assets/content/nursery_en_in.json',
  'assets/content/alphabet_en_in.json',
  'assets/content/numbers_digits_en_in.json',
  'assets/content/numbers_counting_en_in.json',
  'assets/content/words_class1_en_in.json',
  'assets/content/maths_class1_en_in.json',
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

  runApp(RekhaApp(
    state: state,
    curriculum: curriculum,
    voice: BundledVoice(),
  ));
}

class RekhaApp extends StatelessWidget {
  const RekhaApp({
    super.key,
    required this.state,
    required this.curriculum,
    required this.voice,
  });

  final AppState state;
  final Curriculum curriculum;
  final Voice voice;

  @override
  Widget build(BuildContext context) {
    return VoiceScope(
      voice: voice,
      child: AppScope(
        state: state,
        child: MaterialApp(
          title: 'Rekha',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          home: _Root(curriculum: curriculum),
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
