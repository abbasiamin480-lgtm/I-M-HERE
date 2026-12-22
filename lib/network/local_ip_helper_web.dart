class LocalNetworkInfo {
  const LocalNetworkInfo({
    required this.primaryIp,
    required this.allIps,
    this.broadcastTargets = const [],
  });

  final String primaryIp;
  final List<String> allIps;
  final List<Object> broadcastTargets;
}

class LocalIpHelper {
  LocalIpHelper._();

  static Future<LocalNetworkInfo> inspectLocalInterfaces() async {
    return const LocalNetworkInfo(
      primaryIp: '127.0.0.1',
      allIps: ['127.0.0.1'],
      broadcastTargets: [],
    );
  }

  static bool isValidIpv4(String raw) {
    final parts = raw.trim().split('.');
    if (parts.length != 4) return false;
    for (final part in parts) {
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255) {
        return false;
      }
    }
    return true;
  }
}
