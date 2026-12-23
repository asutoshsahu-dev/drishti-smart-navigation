import 'dart:io';

Future<bool> lookupHostReachability(String host, Duration timeout) async {
  try {
    final result = await InternetAddress.lookup(host).timeout(timeout);
    return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}
