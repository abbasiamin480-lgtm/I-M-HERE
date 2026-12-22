import 'dart:io';

class LocalNetworkInfo {
  const LocalNetworkInfo({
    required this.primaryIp,
    required this.allIps,
    required this.broadcastTargets,
  });

  final String primaryIp;
  final List<String> allIps;
  final List<InternetAddress> broadcastTargets;
}

class LocalIpHelper {
  LocalIpHelper._();

  static Future<LocalNetworkInfo> inspectLocalInterfaces() async {
    final candidates = <_IpCandidate>[];
    final broadcastStrings = <String>{'255.255.255.255'};

    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );

      for (final iface in interfaces) {
        final ifaceLower = iface.name.toLowerCase();
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (!_isUsableIpv4(ip)) continue;

          final score = _scoreInterface(ifaceLower, ip);
          candidates.add(_IpCandidate(ip: ip, score: score));

          final parts = ip.split('.');
          if (parts.length == 4) {
            broadcastStrings.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
          }
        }
      }
    } catch (_) {
      // Fallback handled below when no interfaces are readable.
    }

    candidates.sort((a, b) => b.score.compareTo(a.score));
    final allIps = candidates.map((c) => c.ip).toSet().toList();
    final primaryIp = allIps.isNotEmpty ? allIps.first : '127.0.0.1';

    final broadcastTargets = <InternetAddress>[];
    for (final target in broadcastStrings) {
      final parsed = InternetAddress.tryParse(target);
      if (parsed != null) {
        broadcastTargets.add(parsed);
      }
    }

    return LocalNetworkInfo(
      primaryIp: primaryIp,
      allIps: allIps,
      broadcastTargets: broadcastTargets,
    );
  }

  static bool isValidIpv4(String raw) {
    final trimmed = raw.trim();
    final parsed = InternetAddress.tryParse(trimmed);
    if (parsed == null || parsed.type != InternetAddressType.IPv4) {
      return false;
    }
    return trimmed.split('.').length == 4;
  }

  static bool _isUsableIpv4(String ip) {
    if (ip.startsWith('127.') || ip.startsWith('169.254.')) {
      return false;
    }
    return true;
  }

  static int _scoreInterface(String ifaceName, String ip) {
    var score = 0;
    if (ip.startsWith('192.168.43.') || ip.startsWith('192.168.49.')) {
      score += 50; // Typical Android Hotspot / Wi-Fi Direct subnets
    } else if (ip.startsWith('192.168.')) {
      score += 40;
    } else if (ip.startsWith('10.')) {
      score += 30;
    } else if (ip.startsWith('172.')) {
      score += 20;
    }

    if (ifaceName.contains('wlan') ||
        ifaceName.contains('wi-fi') ||
        ifaceName.contains('wifi') ||
        ifaceName.contains('ap') ||
        ifaceName.contains('swlan')) {
      score += 35;
    }
    if (ifaceName.contains('vethernet') ||
        ifaceName.contains('virtual') ||
        ifaceName.contains('vmware') ||
        ifaceName.contains('tun') ||
        ifaceName.contains('rmnet')) {
      score -= 40;
    }
    return score;
  }
}

class _IpCandidate {
  const _IpCandidate({required this.ip, required this.score});

  final String ip;
  final int score;
}
