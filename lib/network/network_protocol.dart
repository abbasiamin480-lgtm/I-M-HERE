class NetworkProtocol {
  NetworkProtocol._();

  static const int webSocketPort = 8080;
  static const int udpDiscoveryPort = 45454;
  static const String discoveryMagic = 'LIGHTS_OUT_THE_HUNT_V1';
  static const int maxPlayers = 8;
  static const int minPlayersToStart = 2;

  static const double roamDurationSeconds = 10.0;
  static const double freezeDurationSeconds = 5.0;
  static const double revealDurationSeconds = 2.0;
  static const double huntDurationSeconds = 120.0;

  static const String phaseLobby = 'lobby';
  static const String phaseRoam = 'roam';
  static const String phaseFreeze = 'freeze';
  static const String phaseReveal = 'reveal';
  static const String phaseHunt = 'hunt';
  static const String phaseEnded = 'ended';

  static const String typeJoinRequest = 'join_request';
  static const String typeJoinAccepted = 'join_accepted';
  static const String typeJoinRejected = 'join_rejected';
  static const String typeLobbyState = 'lobby_state';
  static const String typeStartGame = 'start_game';
  static const String typePlayerInput = 'player_input';
  static const String typeGameState = 'game_state';
  static const String typeReturnToLobby = 'return_to_lobby';
}
