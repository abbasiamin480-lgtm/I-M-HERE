import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'core/theme/horror_theme.dart';
import 'network/network_controller.dart';
import 'screens/game_screen.dart';
import 'screens/lobby_screen.dart';
import 'screens/title_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  runApp(const LightsOutApp());
}

class LightsOutApp extends StatefulWidget {
  const LightsOutApp({super.key});

  @override
  State<LightsOutApp> createState() => _LightsOutAppState();
}

class _LightsOutAppState extends State<LightsOutApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final NetworkController _controller;

  @override
  void initState() {
    super.initState();
    _controller = NetworkController();

    _controller.onNavigateToLobby = () {
      final nav = _navigatorKey.currentState;
      if (nav == null) return;
      nav.pushReplacement(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/lobby'),
          builder: (_) => LobbyScreen(controller: _controller),
        ),
      );
    };

    _controller.onNavigateToGame = () {
      final nav = _navigatorKey.currentState;
      if (nav == null) return;
      nav.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/game'),
          builder: (_) => GameScreen(controller: _controller),
        ),
      );
    };

    _controller.onReturnedToLobby = () {
      final nav = _navigatorKey.currentState;
      if (nav == null) return;
      nav.popUntil(
        (route) => route.settings.name == '/lobby' || route.isFirst,
      );
    };

    _controller.onDisconnectedFromMatch = () {
      final nav = _navigatorKey.currentState;
      if (nav == null) return;
      nav.popUntil((route) => route.isFirst);
    };
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lights Out: The Hunt',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      theme: HorrorPalette.buildTheme(),
      home: TitleScreen(controller: _controller),
    );
  }
}
