import 'dart:async';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lights_out_the_hunt/core/services/audio_manager.dart';
import 'package:lights_out_the_hunt/core/theme/horror_theme.dart';
import 'package:lights_out_the_hunt/game/bot_ai_controller.dart';
import 'package:lights_out_the_hunt/game/lights_out_game.dart';
import 'package:lights_out_the_hunt/game/mansion_layout.dart';
import 'package:lights_out_the_hunt/game/mansion_world.dart';
import 'package:lights_out_the_hunt/game/mansion_pathfinder.dart';
import 'package:lights_out_the_hunt/main.dart';
import 'package:lights_out_the_hunt/network/game_client.dart';
import 'package:lights_out_the_hunt/network/host_server.dart';
import 'package:lights_out_the_hunt/network/network_controller.dart';
import 'package:lights_out_the_hunt/network/network_protocol.dart';
import 'package:lights_out_the_hunt/screens/game_screen.dart';
import 'package:lights_out_the_hunt/screens/join_screen.dart';
import 'package:lights_out_the_hunt/screens/lobby_screen.dart';
import 'package:lights_out_the_hunt/screens/title_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('MansionLayout rooms, doorways, and wall collisions work', () {
    expect(MansionLayout.width, 2000.0);
    expect(MansionLayout.height, 1400.0);
    expect(MansionLayout.roomNameAt(900, 200), 'FOYER');
    expect(MansionLayout.roomNameAt(200, 200), 'LIBRARY');
    expect(MansionLayout.roomNameAt(1700, 200), 'DINING HALL');
    expect(MansionLayout.roomNameAt(200, 1100), 'KITCHEN');
    expect(MansionLayout.roomNameAt(1700, 1100), 'BASEMENT STAIRS');
    expect(MansionLayout.roomNameAt(1000, 700), 'CENTRAL HALLWAY');

    for (final spawn in MansionLayout.foyerSpawnPoints) {
      expect(MansionLayout.roomNameAt(spawn.dx, spawn.dy), 'FOYER');
    }

    final blocked = MansionLayout.resolveCollisions(625, 100);
    expect(blocked.dx, lessThanOrEqualTo(620 - MansionLayout.playerRadius));

    final doorway = MansionLayout.resolveCollisions(632, 300);
    expect(doorway.dx, closeTo(632, 0.01));
    expect(doorway.dy, closeTo(300, 0.01));
  });

  testWidgets('Local Multiplayer screen renders I\'m here title and main actions', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final controller = NetworkController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: HorrorPalette.buildTheme(),
        home: TitleScreen(controller: controller),
      ),
    );
    await tester.pump();

    expect(find.text("I'm here"), findsOneWidget);
    expect(find.text('HOST GAME'), findsOneWidget);
    expect(find.text('JOIN GAME'), findsOneWidget);
    expect(find.text('SURVIVOR CALLSIGN'), findsOneWidget);
  });

  testWidgets('Splash -> Start -> HowToPlay/Settings -> Mode Selection -> Bot Setup', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const LightsOutApp(skipSplashDelay: true));
    await tester.pump();

    // Screen 1: Splash Screen
    expect(find.text("I'm here"), findsOneWidget);
    expect(find.text('LOCKING THE DOORS...'), findsOneWidget);

    // Advance past short splash animation -> transitions to Start Screen
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    // Screen 2: Start Screen
    expect(find.text("I'm here"), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
    expect(find.text('HOW TO PLAY'), findsOneWidget);

    // Open How To Play 3-card dialog
    await tester.tap(find.text('HOW TO PLAY'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('SPREAD OUT & 5s FREEZE'), findsOneWidget);
    expect(find.text('REPAIR 4 FUSES TO ESCAPE'), findsOneWidget);
    expect(find.text('RESCUE CAGED TEAMMATES'), findsOneWidget);
    await tester.tap(find.text('GOT IT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Open Settings Modal and verify Music & SFX controls
    await tester.tap(find.byTooltip('SETTINGS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('AUDIO SETTINGS'), findsOneWidget);
    expect(find.text("MUSIC (I'm here)"), findsOneWidget);
    expect(find.text('SOUND EFFECTS (SFX)'), findsOneWidget);
    await AudioManager.instance.toggleBgmMute();
    expect(AudioManager.instance.bgmMuted, isTrue);
    await AudioManager.instance.toggleBgmMute();
    expect(AudioManager.instance.bgmMuted, isFalse);
    await tester.tap(find.text('DONE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Tap START -> Screen 3: Mode Selection
    await tester.tap(find.text('START'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('OFFLINE VS BOTS'), findsOneWidget);
    expect(find.text('LOCAL MULTIPLAYER'), findsOneWidget);

    // Open Bot Match Setup
    await tester.tap(find.text('OFFLINE VS BOTS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('BOT COUNT (3–5)'), findsOneWidget);
    expect(find.text('DIFFICULTY'), findsOneWidget);
    expect(find.text('ROLE PREFERENCE'), findsOneWidget);
    expect(find.text('START HUNT'), findsOneWidget);
  });

  testWidgets('Join screen shows auto-discovered rooms and manual IP input', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final controller = NetworkController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: HorrorPalette.buildTheme(),
        home: JoinScreen(controller: controller),
      ),
    );
    await tester.pump();

    expect(find.text('AUTO-DISCOVERED ROOMS'), findsOneWidget);
    expect(find.text('MANUAL IP CONNECT'), findsOneWidget);
    expect(find.text('CONNECT TO IP'), findsOneWidget);
  });

  testWidgets('Lobby enables START GAME only when >= 2 players connected', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final controller = NetworkController();
    addTearDown(controller.dispose);

    await tester.runAsync(() async {
      final hosted = await controller.hostGame(
        playerName: 'HostOne',
        colorValue: 0xFFFF3B30,
        port: 0,
      );
      expect(hosted, isTrue);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: HorrorPalette.buildTheme(),
        home: LobbyScreen(controller: controller),
      ),
    );
    await tester.pump();

    expect(find.text('HostOne'), findsOneWidget);
    expect(controller.canStartGame, isFalse);
    expect(find.textContaining('Waiting for at least 2 players'), findsOneWidget);

    final client = GameClient(
      onRoomsChanged: () {},
      onConnectedToLobby: () {},
      onStateChanged: () {},
      onGameStarted: () {},
      onReturnedToLobby: () {},
      onError: (_) {},
      onDisconnected: () {},
    );
    addTearDown(() => client.disconnect(silent: true));

    await tester.runAsync(() async {
      await client.connect(
        hostIp: '127.0.0.1',
        port: controller.hostPort,
        playerName: 'GuestTwo',
        colorValue: 0xFFFFD580,
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();

    expect(controller.players.length, 2);
    expect(controller.canStartGame, isTrue);
    expect(find.text('GuestTwo'), findsOneWidget);
    expect(find.text('START GAME'), findsOneWidget);

    await tester.runAsync(() => controller.leaveSession());
  });

  testWidgets('GameScreen renders ROAM banner, Stamina, and Sprint', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final controller = NetworkController();
    addTearDown(controller.dispose);

    final client = GameClient(
      onRoomsChanged: () {},
      onConnectedToLobby: () {},
      onStateChanged: () {},
      onGameStarted: () {},
      onReturnedToLobby: () {},
      onError: (_) {},
      onDisconnected: () {},
    );
    addTearDown(() => client.disconnect(silent: true));

    await tester.runAsync(() async {
      await controller.hostGame(
        playerName: 'Warden',
        colorValue: 0xFFFF3B30,
        port: 0,
      );
      await client.connect(
        hostIp: '127.0.0.1',
        port: controller.hostPort,
        playerName: 'Runner',
        colorValue: 0xFFFFD580,
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(controller.startGame(), isTrue);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: HorrorPalette.buildTheme(),
        home: GameScreen(controller: controller),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('SPREAD OUT...'), findsOneWidget);
    expect(find.text('SPRINT'), findsOneWidget);
    expect(find.text('STAMINA'), findsOneWidget);
    expect(find.text('LIGHT ON'), findsOneWidget);

    await tester.runAsync(() => controller.leaveSession());
  });

  test('State machine runs ROAM -> FREEZE -> REVEAL -> HUNT & abilities', () async {
    final hostUpdated = Completer<void>();
    final clientJoined = Completer<void>();
    final clientStarted = Completer<void>();
    final freezeReached = Completer<void>();
    final revealReached = Completer<void>();
    final huntReached = Completer<void>();

    late HostServer host;
    late GameClient client;

    host = HostServer(
      onStateChanged: () {
        if (host.players.length == 2 && !hostUpdated.isCompleted) {
          hostUpdated.complete();
        }
        if (host.gamePhase == NetworkProtocol.phaseFreeze &&
            !freezeReached.isCompleted) {
          freezeReached.complete();
        } else if (host.gamePhase == NetworkProtocol.phaseReveal &&
            !revealReached.isCompleted) {
          revealReached.complete();
        } else if (host.gamePhase == NetworkProtocol.phaseHunt &&
            !huntReached.isCompleted) {
          huntReached.complete();
        }
      },
      onGameStarted: () {},
      onReturnedToLobby: () {},
    );

    client = GameClient(
      onRoomsChanged: () {},
      onConnectedToLobby: () {
        if (!clientJoined.isCompleted) {
          clientJoined.complete();
        }
      },
      onStateChanged: () {},
      onGameStarted: () {
        if (!clientStarted.isCompleted) {
          clientStarted.complete();
        }
      },
      onReturnedToLobby: () {},
      onError: (err) => fail('Client error: $err'),
      onDisconnected: () {},
    );

    await host.start(
      hostName: 'Warden',
      hostColorValue: 0xFFFF3B30,
      port: 0,
    );

    await client.connect(
      hostIp: '127.0.0.1',
      port: host.boundPort,
      playerName: 'Runner',
      colorValue: 0xFFFFD580,
    );

    await Future.wait([
      hostUpdated.future.timeout(const Duration(seconds: 5)),
      clientJoined.future.timeout(const Duration(seconds: 5)),
    ]);

    expect(
      host.startGame(
        roamSeconds: 0.25,
        freezeSeconds: 0.20,
        revealSeconds: 0.20,
        huntSeconds: 120.0,
      ),
      isTrue,
    );
    await clientStarted.future.timeout(const Duration(seconds: 5));

    // Phase 1: ROAM in Foyer, no Monster assigned yet, sprint drains stamina
    expect(host.gamePhase, NetworkProtocol.phaseRoam);
    for (final p in host.players) {
      expect(p.isHunter, isFalse);
      expect(MansionLayout.roomNameAt(p.x, p.y), 'FOYER');
    }

    client.sendInput(
      dx: 1.0,
      dy: 0.0,
      angle: 0.0,
      flashlightOn: true,
      isSprinting: true,
    );
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final roamingClient =
        client.players.firstWhere((p) => p.id == client.playerId);
    expect(roamingClient.isSprinting, isTrue);
    expect(roamingClient.stamina, lessThan(100.0));

    // Phase 2: FREEZE locks all players
    await freezeReached.future.timeout(const Duration(seconds: 5));
    expect(host.gamePhase, NetworkProtocol.phaseFreeze);
    for (final p in host.players) {
      expect(p.vx, 0.0);
      expect(p.vy, 0.0);
      expect(p.isHunter, isFalse);
    }

    // Phase 3: REVEAL picks 1 Monster and stuns Monster while Survivor moves
    await revealReached.future.timeout(const Duration(seconds: 5));
    expect(host.gamePhase, NetworkProtocol.phaseReveal);
    expect(host.players.where((p) => p.isHunter).length, 1);

    final monsterDuringReveal = host.players.firstWhere((p) => p.isHunter);
    expect(monsterDuringReveal.vx, 0.0);
    expect(monsterDuringReveal.vy, 0.0);

    // Phase 4: HUNT unlocks Monster and abilities (Lunge & Blood Sense)
    await huntReached.future.timeout(const Duration(seconds: 5));
    expect(host.gamePhase, NetworkProtocol.phaseHunt);

    final monster = host.players.firstWhere((p) => p.isHunter);
    if (monster.id == host.hostPlayerId) {
      host.updateHostInput(
        dx: 1.0,
        dy: 0.0,
        angle: 0.0,
        flashlightOn: true,
        isSprinting: false,
        lungeTriggered: true,
        bloodSenseTriggered: true,
      );
    } else {
      client.sendInput(
        dx: 1.0,
        dy: 0.0,
        angle: 0.0,
        flashlightOn: true,
        isSprinting: false,
        lungeTriggered: true,
        bloodSenseTriggered: true,
      );
    }

    await Future<void>.delayed(const Duration(milliseconds: 140));
    final updatedMonster = host.players.firstWhere((p) => p.isHunter);
    expect(updatedMonster.isLunging, isTrue);
    expect(updatedMonster.bloodSenseActive, isTrue);
    expect(updatedMonster.lungeCooldown, greaterThan(0.0));
    expect(updatedMonster.bloodSenseCooldown, greaterThan(0.0));

    await client.disconnect(silent: true);
    await host.stop();
  });

  test(
    'Catch, 25s/15s Cursed Cage, Rescue Boost, Death, Anti-Cheat Spectator & Win',
    () async {
      final client1Joined = Completer<void>();
      final client2Joined = Completer<void>();
      final huntReached = Completer<void>();

      late HostServer host;
      late GameClient client1;
      late GameClient client2;

      host = HostServer(
        onStateChanged: () {
          if (host.gamePhase == NetworkProtocol.phaseHunt &&
              !huntReached.isCompleted) {
            huntReached.complete();
          }
        },
        onGameStarted: () {},
        onReturnedToLobby: () {},
      );

      client1 = GameClient(
        onRoomsChanged: () {},
        onConnectedToLobby: () {
          if (!client1Joined.isCompleted) client1Joined.complete();
        },
        onStateChanged: () {},
        onGameStarted: () {},
        onReturnedToLobby: () {},
        onError: (err) => fail('Client1 error: $err'),
        onDisconnected: () {},
      );

      client2 = GameClient(
        onRoomsChanged: () {},
        onConnectedToLobby: () {
          if (!client2Joined.isCompleted) client2Joined.complete();
        },
        onStateChanged: () {},
        onGameStarted: () {},
        onReturnedToLobby: () {},
        onError: (err) => fail('Client2 error: $err'),
        onDisconnected: () {},
      );

      await host.start(
        hostName: 'HostPlayer',
        hostColorValue: 0xFFFF3B30,
        port: 0,
      );
      await client1.connect(
        hostIp: '127.0.0.1',
        port: host.boundPort,
        playerName: 'SurvA',
        colorValue: 0xFFFFD580,
      );
      await client2.connect(
        hostIp: '127.0.0.1',
        port: host.boundPort,
        playerName: 'SurvB',
        colorValue: 0xFF5CE1E6,
      );

      await Future.wait([
        client1Joined.future.timeout(const Duration(seconds: 5)),
        client2Joined.future.timeout(const Duration(seconds: 5)),
      ]);

      expect(
        host.startGame(
          roamSeconds: 0.1,
          freezeSeconds: 0.1,
          revealSeconds: 0.1,
          huntSeconds: 120.0,
          cageFirstSeconds: 25.0,
          cageRepeatSeconds: 15.0,
          rescueDurationSeconds: 0.25,
        ),
        isTrue,
      );
      await huntReached.future.timeout(const Duration(seconds: 5));

      final monster = host.players.firstWhere((p) => p.isHunter);
      final survivors = host.players.where((p) => !p.isHunter).toList();
      expect(survivors.length, 2);
      final surv1 = survivors[0];
      final surv2 = survivors[1];

      // Keep surv2 far away so Monster catches only surv1
      host.setPlayerPositionForTest(surv2.id, 1700, 1200);
      host.setPlayerPositionForTest(surv1.id, 800, 200);
      host.setPlayerPositionForTest(monster.id, 805, 200);

      await Future<void>.delayed(const Duration(milliseconds: 120));
      var s1State = host.players.firstWhere((p) => p.id == surv1.id);
      expect(s1State.isCaged, isTrue);
      expect(s1State.cageTimer, greaterThan(20.0));
      expect(s1State.cageTimer, lessThanOrEqualTo(25.0));
      expect(host.gamePhase, NetworkProtocol.phaseHunt);

      // Move Monster away and bring surv2 close to rescue surv1
      host.setPlayerPositionForTest(monster.id, 200, 200);
      host.setPlayerPositionForTest(surv2.id, s1State.x + 30, s1State.y);

      void sendForPlayer(String pid, {required bool rescue}) {
        if (pid == host.hostPlayerId) {
          host.updateHostInput(
            dx: 0,
            dy: 0,
            angle: 0,
            flashlightOn: true,
            isSprinting: false,
            isRescuing: rescue,
          );
        } else if (pid == client1.playerId) {
          client1.sendInput(
            dx: 0,
            dy: 0,
            angle: 0,
            flashlightOn: true,
            isSprinting: false,
            isRescuing: rescue,
          );
        } else {
          client2.sendInput(
            dx: 0,
            dy: 0,
            angle: 0,
            flashlightOn: true,
            isSprinting: false,
            isRescuing: rescue,
          );
        }
      }

      sendForPlayer(surv2.id, rescue: true);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      sendForPlayer(surv2.id, rescue: false);

      s1State = host.players.firstWhere((p) => p.id == surv1.id);
      var s2State = host.players.firstWhere((p) => p.id == surv2.id);
      expect(s1State.isCaged, isFalse);
      expect(s1State.rescueCount, 1);
      expect(s1State.hasSpeedBoost, isTrue);
      expect(s2State.hasSpeedBoost, isTrue);

      // Wait out grace period, move surv2 away, and catch surv1 a 2nd time -> 15s timer
      await Future<void>.delayed(const Duration(milliseconds: 900));
      host.setPlayerPositionForTest(surv2.id, 1700, 1200);
      host.setPlayerPositionForTest(monster.id, s1State.x + 5, s1State.y);

      await Future<void>.delayed(const Duration(milliseconds: 120));
      s1State = host.players.firstWhere((p) => p.id == surv1.id);
      expect(s1State.isCaged, isTrue);
      expect(s1State.cageTimer, greaterThan(10.0));
      expect(s1State.cageTimer, lessThanOrEqualTo(15.0));

      // Re-run with short 0.20s cage timer to deterministically verify permanent
      // death, Monster instant win when all dead/caged, and Anti-Cheat Spectator
      await client1.disconnect(silent: true);
      await client2.disconnect(silent: true);
      await host.stop();

      // Catch the last survivor in a fresh quick match and verify permanent death
      // + anti-cheat spectator filtering on a real NetworkController client.
      final host2 = HostServer(
        onStateChanged: () {},
        onGameStarted: () {},
        onReturnedToLobby: () {},
      );
      final c1Done = Completer<void>();
      final c2Done = Completer<void>();
      final c1Ctrl = NetworkController()
        ..onNavigateToLobby = () {
          if (!c1Done.isCompleted) c1Done.complete();
        };
      final c2Ctrl = NetworkController()
        ..onNavigateToLobby = () {
          if (!c2Done.isCompleted) c2Done.complete();
        };
      addTearDown(() async {
        c1Ctrl.dispose();
        c2Ctrl.dispose();
        await host2.stop();
      });

      await host2.start(
        hostName: 'Host2',
        hostColorValue: 0xFFFF3B30,
        port: 0,
      );
      await c1Ctrl.joinRoom(
        hostIp: '127.0.0.1',
        port: host2.boundPort,
        playerName: 'SpecA',
        colorValue: 0xFFFFD580,
      );
      await c2Ctrl.joinRoom(
        hostIp: '127.0.0.1',
        port: host2.boundPort,
        playerName: 'SpecB',
        colorValue: 0xFF5CE1E6,
      );
      await Future.wait([
        c1Done.future.timeout(const Duration(seconds: 5)),
        c2Done.future.timeout(const Duration(seconds: 5)),
      ]);

      expect(
        host2.startGame(
          roamSeconds: 0.05,
          freezeSeconds: 0.05,
          revealSeconds: 0.05,
          huntSeconds: 120.0,
          cageFirstSeconds: 0.20,
          cageRepeatSeconds: 0.15,
        ),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 280));
      expect(host2.gamePhase, NetworkProtocol.phaseHunt);

      final m2 = host2.players.firstWhere((p) => p.isHunter);
      final clientSurvivors = host2.players
          .where((p) => !p.isHunter && p.id != host2.hostPlayerId)
          .toList();
      final victimId = clientSurvivors.first.id;
      final victimCtrl = victimId == c1Ctrl.localPlayerId ? c1Ctrl : c2Ctrl;

      // Keep other survivor safe, cage victim, wait for 0.20s timer -> permanent death
      for (final p in host2.players) {
        if (!p.isHunter && p.id != victimId) {
          host2.setPlayerPositionForTest(p.id, 1700, 1200);
        }
      }
      host2.setPlayerPositionForTest(victimId, 800, 200);
      host2.setPlayerPositionForTest(m2.id, 805, 200);

      await Future<void>.delayed(const Duration(milliseconds: 420));
      final deadVictim = host2.players.firstWhere((p) => p.id == victimId);
      expect(deadVictim.isAlive, isFalse);
      expect(deadVictim.isCaged, isFalse);

      // Victim enters Anti-Cheat Spectator Mode: ONLY living Survivors, NEVER Monster
      expect(victimCtrl.isSpectating, isTrue);
      expect(victimCtrl.spectatableSurvivors.isNotEmpty, isTrue);
      expect(
        victimCtrl.spectatableSurvivors.any((p) => p.isHunter),
        isFalse,
      );
      expect(victimCtrl.cameraTargetPlayer?.isHunter, isFalse);
      expect(victimCtrl.cameraTargetPlayer?.isAlive, isTrue);

      // Catch remaining free survivor -> Monster wins immediately
      final lastSurvivor = host2.players.firstWhere(
        (p) => !p.isHunter && p.isAlive && !p.isCaged,
      );
      host2.setPlayerPositionForTest(m2.id, lastSurvivor.x + 4, lastSurvivor.y);
      await Future<void>.delayed(const Duration(milliseconds: 140));

      expect(host2.gamePhase, NetworkProtocol.phaseEnded);
      expect(host2.winner, 'THE MONSTER FEASTED!');
    },
  );

  test(
    'Fuse Boxes save progress, 4/4 repair wins, Closets hide/check, Slam Doors delay Monster',
    () async {
      final cJoined = Completer<void>();
      final huntReached = Completer<void>();

      late HostServer host;
      late GameClient client;

      host = HostServer(
        onStateChanged: () {
          if (host.gamePhase == NetworkProtocol.phaseHunt &&
              !huntReached.isCompleted) {
            huntReached.complete();
          }
        },
        onGameStarted: () {},
        onReturnedToLobby: () {},
      );

      client = GameClient(
        onRoomsChanged: () {},
        onConnectedToLobby: () {
          if (!cJoined.isCompleted) cJoined.complete();
        },
        onStateChanged: () {},
        onGameStarted: () {},
        onReturnedToLobby: () {},
        onError: (err) => fail('Client error: $err'),
        onDisconnected: () {},
      );

      await host.start(
        hostName: 'HostObj',
        hostColorValue: 0xFFFF3B30,
        port: 0,
      );
      await client.connect(
        hostIp: '127.0.0.1',
        port: host.boundPort,
        playerName: 'SurvObj',
        colorValue: 0xFFFFD580,
      );
      await cJoined.future.timeout(const Duration(seconds: 5));

      expect(
        host.startGame(
          roamSeconds: 0.05,
          freezeSeconds: 0.05,
          revealSeconds: 0.05,
          huntSeconds: 120.0,
          fuseRepairSeconds: 0.20,
          doorSmashSeconds: 0.20,
        ),
        isTrue,
      );
      await huntReached.future.timeout(const Duration(seconds: 5));

      final monster = host.players.firstWhere((p) => p.isHunter);
      final survivor = host.players.firstWhere((p) => !p.isHunter);

      void sendFor(
        String pid, {
        double dx = 0,
        bool isRepairing = false,
        bool interactTriggered = false,
      }) {
        if (pid == host.hostPlayerId) {
          host.updateHostInput(
            dx: dx,
            dy: 0,
            angle: 0,
            flashlightOn: true,
            isSprinting: false,
            isRepairing: isRepairing,
            interactTriggered: interactTriggered,
          );
        } else {
          client.sendInput(
            dx: dx,
            dy: 0,
            angle: 0,
            flashlightOn: true,
            isSprinting: false,
            isRepairing: isRepairing,
            interactTriggered: interactTriggered,
          );
        }
      }

      // 1. Slam Door close + Monster smash delay
      final door = host.slamDoors.first;
      host.setPlayerPositionForTest(
        survivor.id,
        door.center.dx,
        door.center.dy - 45,
      );
      host.setPlayerPositionForTest(monster.id, 1800, 200);
      sendFor(survivor.id, interactTriggered: true);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(host.slamDoors.first.isClosed, isTrue);

      // Monster approaches closed Slam Door and smashes it open after delay
      host.setPlayerPositionForTest(
        monster.id,
        door.center.dx,
        door.center.dy + 34,
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(host.slamDoors.first.isClosed, isFalse);

      // 2. Hiding Closet: Survivor hides -> Monster cannot passively catch -> CHECK pulls out
      final closet = host.closets.first;
      host.setPlayerPositionForTest(monster.id, 1800, 1200);
      host.setPlayerPositionForTest(survivor.id, closet.x + 15, closet.y);
      sendFor(survivor.id, interactTriggered: true);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(
        host.players.firstWhere((p) => p.id == survivor.id).isHiding,
        isTrue,
      );

      // Move Monster right next to closet: Survivor stays hidden until CHECK
      host.setPlayerPositionForTest(monster.id, closet.x + 20, closet.y);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(
        host.players.firstWhere((p) => p.id == survivor.id).isCaged,
        isFalse,
      );

      // Monster taps CHECK -> pulls Survivor out into Cursed Cage
      sendFor(monster.id, interactTriggered: true);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(
        host.players.firstWhere((p) => p.id == survivor.id).isCaged,
        isTrue,
      );

      // Now test Fuse Box partial progress saved + 4/4 repair win
      await client.disconnect(silent: true);
      await host.stop();

      final h3 = HostServer(
        onStateChanged: () {},
        onGameStarted: () {},
        onReturnedToLobby: () {},
      );
      final c3Joined = Completer<void>();
      final c3 = GameClient(
        onRoomsChanged: () {},
        onConnectedToLobby: () {
          if (!c3Joined.isCompleted) c3Joined.complete();
        },
        onStateChanged: () {},
        onGameStarted: () {},
        onReturnedToLobby: () {},
        onError: (err) => fail('c3 error: $err'),
        onDisconnected: () {},
      );
      await h3.start(hostName: 'H3', hostColorValue: 0xFFFF3B30, port: 0);
      await c3.connect(
        hostIp: '127.0.0.1',
        port: h3.boundPort,
        playerName: 'S3',
        colorValue: 0xFFFFD580,
      );
      await c3Joined.future.timeout(const Duration(seconds: 5));

      expect(
        h3.startGame(
          roamSeconds: 0.05,
          freezeSeconds: 0.05,
          revealSeconds: 0.05,
          huntSeconds: 120.0,
          fuseRepairSeconds: 0.30,
        ),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 280));
      expect(h3.gamePhase, NetworkProtocol.phaseHunt);

      final m3 = h3.players.firstWhere((p) => p.isHunter);
      final s3 = h3.players.firstWhere((p) => !p.isHunter);
      h3.setPlayerPositionForTest(m3.id, 1000, 700);

      void sendH3(String pid, {required bool repair}) {
        if (pid == h3.hostPlayerId) {
          h3.updateHostInput(
            dx: 0,
            dy: 0,
            angle: 0,
            flashlightOn: true,
            isSprinting: false,
            isRepairing: repair,
          );
        } else {
          c3.sendInput(
            dx: 0,
            dy: 0,
            angle: 0,
            flashlightOn: true,
            isSprinting: false,
            isRepairing: repair,
          );
        }
      }

      // Partial repair on box 0 -> interrupt -> progress must remain saved
      final box0 = h3.fuseBoxes[0];
      h3.setPlayerPositionForTest(s3.id, box0.x + 25, box0.y);
      sendH3(s3.id, repair: true);
      await Future<void>.delayed(const Duration(milliseconds: 140));
      sendH3(s3.id, repair: false);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final savedProgress = h3.fuseBoxes[0].progress;
      expect(savedProgress, greaterThan(0.0));
      expect(h3.fuseBoxes[0].isRepaired, isFalse);

      // Finish all 4 fuse boxes -> Survivors win immediately!
      for (final box in h3.fuseBoxes) {
        h3.setPlayerPositionForTest(s3.id, box.x + 25, box.y);
        sendH3(s3.id, repair: true);
        await Future<void>.delayed(const Duration(milliseconds: 380));
        sendH3(s3.id, repair: false);
      }

      expect(h3.fuseBoxes.every((b) => b.isRepaired), isTrue);
      expect(h3.gamePhase, NetworkProtocol.phaseEnded);
      expect(h3.winner, 'SURVIVORS ESCAPED!');

      await c3.disconnect(silent: true);
      await h3.stop();
    },
  );

  test('MansionPathfinder A* navigates between all mansion rooms cleanly', () {
    final pathfinder = MansionPathfinder.instance;
    const waypoints = [
      Offset(200, 200), // Library
      Offset(1000, 180), // Foyer
      Offset(1700, 200), // Dining Hall
      Offset(1000, 710), // Central Hallway
      Offset(200, 1100), // Kitchen
      Offset(1000, 1100), // Lower Gallery
      Offset(1800, 1150), // Basement Stairs
    ];

    for (var i = 0; i < waypoints.length; i++) {
      for (var j = 0; j < waypoints.length; j++) {
        if (i == j) continue;
        final path = pathfinder.findPath(
          waypoints[i],
          waypoints[j],
          avoidClosedDoors: true,
        );
        expect(path, isNotEmpty);
        expect((path.last - waypoints[j]).distance, lessThan(1.0));
        for (final pt in path) {
          for (final wall in MansionLayout.allSolidWalls) {
            expect(wall.contains(pt), isFalse);
          }
        }
      }
    }
  });

  test('Offline vs Bots respects role preferences and runs AI navigation', () async {
    final controller = NetworkController();
    addTearDown(controller.dispose);

    await controller.startOfflineBotMatch(
      playerName: 'SoloPlayer',
      colorValue: 0xFFFFD580,
      botCount: 4,
      difficulty: BotDifficulty.nightmare,
      rolePreference: BotRolePreference.survivor,
      navigate: false,
      roamSeconds: 0.12,
      freezeSeconds: 0.12,
      revealSeconds: 0.12,
      huntSeconds: 60.0,
    );

    expect(controller.isOfflineMode, isTrue);
    expect(controller.players.length, 5); // 1 human + 4 bots

    // Wait through ROAM -> FREEZE -> REVEAL -> HUNT
    await Future<void>.delayed(const Duration(milliseconds: 520));
    expect(controller.gamePhase, NetworkProtocol.phaseHunt);
    expect(controller.localPlayer?.isHunter, isFalse);
    expect(controller.players.where((p) => p.isHunter).length, 1);

    // Let bots move during Hunt and verify bots moved away from spawn
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final botPlayers = controller.players.where((p) => p.id != controller.localPlayerId);
    expect(botPlayers.any((b) => b.vx != 0.0 || b.vy != 0.0), isTrue);

    await controller.leaveSession();

    // Verify MONSTER role preference assigns human as Monster
    await controller.startOfflineBotMatch(
      playerName: 'HunterPlayer',
      colorValue: 0xFFFF3B30,
      botCount: 3,
      difficulty: BotDifficulty.normal,
      rolePreference: BotRolePreference.monster,
      navigate: false,
      roamSeconds: 0.10,
      freezeSeconds: 0.10,
      revealSeconds: 0.10,
      huntSeconds: 60.0,
    );
    await Future<void>.delayed(const Duration(milliseconds: 420));
    expect(controller.players.length, 4);
    expect(controller.localPlayer?.isHunter, isTrue);
    await controller.leaveSession();
  });

  testWidgets(
    'Splash -> Start -> Offline vs Bots -> START HUNT mounts GameScreen & camera follows player',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(const LightsOutApp(skipSplashDelay: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      // Tap START -> Mode Selection
      await tester.tap(find.text('START'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      // Tap OFFLINE VS BOTS -> Bot Setup
      await tester.tap(find.text('OFFLINE VS BOTS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Tap START HUNT -> enters GameScreen (pump past MaterialPageRoute 300ms transition)
      await tester.tap(find.text('START HUNT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.byType(GameScreen), findsOneWidget);
      final gameWidgetFinder = find.byType(GameWidget<LightsOutGame>);
      expect(gameWidgetFinder, findsOneWidget);

      final gameBoxSize = tester.getSize(gameWidgetFinder);
      expect(gameBoxSize.width, 1280.0);
      expect(gameBoxSize.height, 720.0);

      expect(find.text('SPREAD OUT...'), findsOneWidget);
      expect(find.textContaining('FUSES: 0/4'), findsOneWidget);

      // Verify LightsOutGame world, actors, and camera tracking
      final gameWidget =
          tester.widget<GameWidget<LightsOutGame>>(gameWidgetFinder);
      final game = gameWidget.game!;
      expect(game.isMounted, isTrue);

      // Advance a few frames so Flame mounts MansionWorld, actors & runs update()
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));

      expect(game.world.isMounted, isTrue);
      expect(game.camera.viewfinder.anchor, Anchor.center);

      final localActor = game.world.localActor;
      expect(localActor, isNotNull);
      expect(
        MansionLayout.roomNameAt(localActor!.position.x, localActor.position.y),
        'FOYER',
      );
      expect(game.world.actors.length, 5);
      for (final actor in game.world.actors) {
        expect(actor.position.x, inInclusiveRange(24.0, MansionLayout.width - 24.0));
        expect(actor.position.y, inInclusiveRange(24.0, MansionLayout.height - 24.0));
      }

      // Camera must be centered on localActor (NOT stuck at 0,0!)
      final camPos = game.camera.viewfinder.position;
      expect(camPos.x, closeTo(localActor.position.x, 5.0));
      expect(camPos.y, closeTo(localActor.position.y, 5.0));
      expect(
        game.camera.visibleWorldRect.contains(
          Offset(localActor.position.x, localActor.position.y),
        ),
        isTrue,
      );

      // Toggle Debug HUD and confirm diagnostics appear
      await tester.tap(find.byIcon(Icons.bug_report));
      await tester.pump();
      expect(find.textContaining('DBG | Phase: roam'), findsOneWidget);

      // Cleanly leave match before disposing test widget tree
      await tester.tap(find.byIcon(Icons.settings));
      await tester.pump();
      await tester.tap(find.text('LEAVE MATCH'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    },
  );

  testWidgets(
    'Phone aspect ratio (800x360 @ 3.0 DPR) mounts MansionWorld, FogOfWarComponent & bots with zero errors',
    (WidgetTester tester) async {
      // 800x360 logical dp at devicePixelRatio 3.0 => 2400x1080 physical px
      tester.view.physicalSize = const Size(2400, 1080);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final controller = NetworkController();
      addTearDown(controller.dispose);

      await tester.runAsync(() async {
        await controller.startOfflineBotMatch(
          playerName: 'PhoneTester',
          colorValue: 0xFFFF3B30,
          botCount: 4,
          difficulty: BotDifficulty.normal,
          rolePreference: BotRolePreference.survivor,
          navigate: false,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: HorrorPalette.buildTheme(),
          home: GameScreen(controller: controller),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));

      final gameWidgetFinder = find.byType(GameWidget<LightsOutGame>);
      expect(gameWidgetFinder, findsOneWidget);
      final size = tester.getSize(gameWidgetFinder);
      expect(size.width, 800.0);
      expect(size.height, 360.0);

      final game = tester.widget<GameWidget<LightsOutGame>>(gameWidgetFinder).game!;
      expect(game.isMounted, isTrue);
      expect(game.world.isMounted, isTrue);
      expect(game.world.loadError, isNull);
      expect(game.errorNotifier.value, isNull);
      expect(find.textContaining('RENDER ERROR:'), findsNothing);

      final fogs = game.world.children.query<FogOfWarComponent>();
      expect(fogs, hasLength(1));
      expect(fogs.first.isMounted, isTrue);
      expect(fogs.first.priority, 1000);

      final localActor = game.world.localActor;
      expect(localActor, isNotNull);
      expect(localActor!.isMounted, isTrue);
      expect(game.world.actors.length, 5);
      expect(game.camera.viewfinder.anchor, Anchor.center);
      expect(game.camera.viewfinder.position.x, closeTo(localActor.position.x, 5.0));
      expect(game.camera.viewfinder.position.y, closeTo(localActor.position.y, 5.0));

      await tester.runAsync(() => controller.leaveSession());
    },
  );

  testWidgets(
    'HUD buttons & Joystick persist across Roam -> Freeze -> Reveal -> Hunt -> Caged -> Rescued -> Spectator (Survivor & Monster)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(2400, 1080);
      tester.view.devicePixelRatio = 3.0; // 800x360 logical phone
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const screenSize = Size(800, 360);

      void assertInsideScreen(Finder finder, String label) {
        expect(finder, findsOneWidget, reason: '$label should be in widget tree');
        final rect = tester.getRect(finder);
        expect(rect.width, greaterThan(0), reason: '$label width > 0');
        expect(rect.height, greaterThan(0), reason: '$label height > 0');
        expect(rect.left, greaterThanOrEqualTo(0.0), reason: '$label left >= 0');
        expect(rect.top, greaterThanOrEqualTo(0.0), reason: '$label top >= 0');
        expect(
          rect.right,
          lessThanOrEqualTo(screenSize.width),
          reason: '$label right <= ${screenSize.width}',
        );
        expect(
          rect.bottom,
          lessThanOrEqualTo(screenSize.height),
          reason: '$label bottom <= ${screenSize.height}',
        );
      }

      double slotOpacity(String slotKey) {
        final slotFinder = find.byKey(ValueKey(slotKey));
        final opacityFinder = find.descendant(
          of: slotFinder,
          matching: find.byType(Opacity),
        );
        return tester.widget<Opacity>(opacityFinder.first).opacity;
      }

      // ── 1. SURVIVOR TIMELINE: Roam -> Freeze -> Reveal -> Hunt -> Caged -> Rescued -> Spectator ──
      final survController = NetworkController();
      addTearDown(survController.dispose);

      await tester.runAsync(() async {
        await survController.startOfflineBotMatch(
          playerName: 'TimelineSurv',
          colorValue: 0xFFFFD580,
          botCount: 3,
          difficulty: BotDifficulty.normal,
          rolePreference: BotRolePreference.survivor,
          navigate: false,
          roamSeconds: 0.25,
          freezeSeconds: 0.25,
          revealSeconds: 0.25,
          huntSeconds: 120.0,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: HorrorPalette.buildTheme(),
          home: GameScreen(
            key: const ValueKey('surv_game_screen'),
            controller: survController,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));

      final initialGameState =
          tester.state<GameWidgetState<LightsOutGame>>(
        find.byType(GameWidget<LightsOutGame>),
      );

      final joystickFinder = find.byKey(const ValueKey('touch_joystick'));

      // Phase: ROAM
      expect(survController.gamePhase, NetworkProtocol.phaseRoam);
      assertInsideScreen(joystickFinder, 'Roam Joystick');
      assertInsideScreen(find.text('SPRINT'), 'Roam Sprint');
      assertInsideScreen(find.text('LIGHT ON'), 'Roam Light');
      expect(slotOpacity('hud_joystick_slot'), 1.0);
      expect(slotOpacity('hud_right_controls_slot'), 1.0);

      // Toggle flashlight to trigger GameScreen.setState and confirm GameWidget is NOT recreated
      await tester.tap(find.text('LIGHT ON'));
      await tester.pump();
      expect(find.text('LIGHT OFF'), findsOneWidget);
      expect(
        identical(
          tester.state<GameWidgetState<LightsOutGame>>(
            find.byType(GameWidget<LightsOutGame>),
          ),
          initialGameState,
        ),
        isTrue,
      );

      // Phase: FREEZE (controls dimmed to 0.35, NOT removed!)
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      expect(survController.gamePhase, NetworkProtocol.phaseFreeze);
      assertInsideScreen(joystickFinder, 'Freeze Joystick');
      assertInsideScreen(find.text('SPRINT'), 'Freeze Sprint');
      assertInsideScreen(find.text('LIGHT OFF'), 'Freeze Light');
      expect(slotOpacity('hud_joystick_slot'), closeTo(0.35, 0.01));
      expect(slotOpacity('hud_right_controls_slot'), closeTo(0.35, 0.01));

      // Phase: REVEAL (Survivor unlocked immediately at 1.0!)
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      expect(survController.gamePhase, NetworkProtocol.phaseReveal);
      assertInsideScreen(joystickFinder, 'Reveal Survivor Joystick');
      assertInsideScreen(find.text('SPRINT'), 'Reveal Survivor Sprint');
      expect(slotOpacity('hud_joystick_slot'), 1.0);
      expect(slotOpacity('hud_right_controls_slot'), 1.0);

      // Phase: HUNT (full 1.0 opacity & interactive)
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      expect(survController.gamePhase, NetworkProtocol.phaseHunt);
      assertInsideScreen(joystickFinder, 'Hunt Survivor Joystick');
      assertInsideScreen(find.text('SPRINT'), 'Hunt Survivor Sprint');
      assertInsideScreen(find.text('LIGHT OFF'), 'Hunt Survivor Light');
      expect(slotOpacity('hud_joystick_slot'), 1.0);
      expect(slotOpacity('hud_right_controls_slot'), 1.0);

      // State: CAGED -> dimmed to 0.35, still in tree & on screen
      final sim = survController.offlineSimForTest!;
      final humanId = survController.localPlayerId;
      sim.players[humanId] = sim.players[humanId]!.copyWith(
        isCaged: true,
        cageTimer: 20.0,
      );
      survController.notifyListenersForTest();
      await tester.pump();
      assertInsideScreen(joystickFinder, 'Caged Joystick');
      assertInsideScreen(find.text('SPRINT'), 'Caged Sprint');
      expect(slotOpacity('hud_joystick_slot'), closeTo(0.35, 0.01));
      expect(slotOpacity('hud_right_controls_slot'), closeTo(0.35, 0.01));

      // State: RESCUED -> immediately returns to 1.0!
      sim.players[humanId] = sim.players[humanId]!.copyWith(
        isCaged: false,
        cageTimer: 0.0,
        rescueCount: 1,
      );
      survController.notifyListenersForTest();
      await tester.pump();
      assertInsideScreen(joystickFinder, 'Rescued Joystick');
      assertInsideScreen(find.text('SPRINT'), 'Rescued Sprint');
      expect(slotOpacity('hud_joystick_slot'), 1.0);
      expect(slotOpacity('hud_right_controls_slot'), 1.0);

      // State: SPECTATOR (dead survivor) -> < PREV and NEXT > buttons visible!
      sim.players[humanId] = sim.players[humanId]!.copyWith(
        isAlive: false,
        isCaged: false,
      );
      survController.notifyListenersForTest();
      await tester.pump();
      expect(survController.isSpectating, isTrue);
      assertInsideScreen(find.text('< PREV'), 'Spectator PREV');
      assertInsideScreen(find.text('NEXT >'), 'Spectator NEXT');

      // Ensure GameWidget remained the exact same state instance throughout
      expect(
        identical(
          tester.state<GameWidgetState<LightsOutGame>>(
            find.byType(GameWidget<LightsOutGame>),
          ),
          initialGameState,
        ),
        isTrue,
      );

      await tester.runAsync(() => survController.leaveSession());

      // ── 2. MONSTER TIMELINE: Roam -> Freeze -> Reveal (stunned 0.35) -> Hunt (1.0) ──
      final monController = NetworkController();
      addTearDown(monController.dispose);

      await tester.runAsync(() async {
        await monController.startOfflineBotMatch(
          playerName: 'TimelineMonster',
          colorValue: 0xFFFF3B30,
          botCount: 3,
          difficulty: BotDifficulty.normal,
          rolePreference: BotRolePreference.monster,
          navigate: false,
          roamSeconds: 0.20,
          freezeSeconds: 0.20,
          revealSeconds: 0.25,
          huntSeconds: 120.0,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: HorrorPalette.buildTheme(),
          home: GameScreen(
            key: const ValueKey('mon_game_screen'),
            controller: monController,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));

      // Advance through Roam -> Freeze -> Reveal (Monster stunned)
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 480)));
      await tester.pump();
      expect(monController.gamePhase, NetworkProtocol.phaseReveal);
      expect(monController.localPlayer?.isHunter, isTrue);
      assertInsideScreen(joystickFinder, 'Reveal Monster Joystick');
      assertInsideScreen(find.text('BLOOD SENSE'), 'Reveal Monster Blood Sense');
      assertInsideScreen(find.text('LUNGE'), 'Reveal Monster Lunge');
      assertInsideScreen(find.text('LIGHT ON'), 'Reveal Monster Light');
      expect(slotOpacity('hud_joystick_slot'), closeTo(0.35, 0.01));
      expect(slotOpacity('hud_right_controls_slot'), closeTo(0.35, 0.01));

      // Advance to Hunt -> Monster unlocked at full 1.0 opacity!
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      expect(monController.gamePhase, NetworkProtocol.phaseHunt);
      assertInsideScreen(joystickFinder, 'Hunt Monster Joystick');
      assertInsideScreen(find.text('BLOOD SENSE'), 'Hunt Monster Blood Sense');
      assertInsideScreen(find.text('LUNGE'), 'Hunt Monster Lunge');
      assertInsideScreen(find.text('LIGHT ON'), 'Hunt Monster Light');
      expect(slotOpacity('hud_joystick_slot'), 1.0);
      expect(slotOpacity('hud_right_controls_slot'), 1.0);

      await tester.runAsync(() => monController.leaveSession());
    },
  );
}
