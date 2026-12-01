import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:injectable/injectable.dart';

/// Whether the device has a network interface at all. A connected interface
/// does not guarantee the server is reachable; requests still time out.
abstract interface class ConnectivityService {
  Future<bool> isOnline();

  /// Emits on every change, `true` when a network became available.
  Stream<bool> watchOnline();
}

@LazySingleton(as: ConnectivityService)
class PlatformConnectivityService implements ConnectivityService {
  PlatformConnectivityService() : _connectivity = Connectivity();

  final Connectivity _connectivity;

  static bool _online(List<ConnectivityResult> r) =>
      r.any((c) => c != ConnectivityResult.none);

  @override
  Future<bool> isOnline() async =>
      _online(await _connectivity.checkConnectivity());

  @override
  Stream<bool> watchOnline() =>
      _connectivity.onConnectivityChanged.map(_online).distinct();
}
