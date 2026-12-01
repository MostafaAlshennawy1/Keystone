import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Domain-friendly network connectivity contract.
abstract interface class NetworkInfo {
  /// Checks whether the device currently has an active network interface.
  Future<bool> get isConnected;

  /// Emits debounced connectivity changes (`true` = online, `false` = offline).
  Stream<bool> get onStatusChange;
}

/// [NetworkInfo] implementation backed by `connectivity_plus`.
///
/// Note: `connectivity_plus` detects interface availability (Wi-Fi/cellular),
/// not guaranteed internet reachability, so remote calls still handle errors.
class ConnectivityNetworkInfo implements NetworkInfo {
  ConnectivityNetworkInfo({
    Connectivity? connectivity,
    Duration debounceDuration = const Duration(milliseconds: 500),
  })  : _connectivity = connectivity ?? Connectivity(),
        _debounceDuration = debounceDuration;

  final Connectivity _connectivity;
  final Duration _debounceDuration;

  @override
  Future<bool> get isConnected async {
    final results = await _connectivity.checkConnectivity();
    return _hasConnection(results);
  }

  @override
  Stream<bool> get onStatusChange {
    return _debounce(
      _connectivity.onConnectivityChanged.map(_hasConnection),
      _debounceDuration,
    ).distinct();
  }

  bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((result) => result != ConnectivityResult.none);
  }

  /// Debounces rapid interface flaps (e.g., switching Wi-Fi -> Cellular)
  /// without adding an external RxDart dependency.
  Stream<bool> _debounce(Stream<bool> source, Duration duration) {
    late final StreamController<bool> controller;
    StreamSubscription<bool>? subscription;
    Timer? timer;

    controller = StreamController<bool>.broadcast(
      onListen: () {
        subscription = source.listen(
          (value) {
            timer?.cancel();
            timer = Timer(duration, () {
              if (!controller.isClosed) {
                controller.add(value);
              }
            });
          },
          onError: controller.addError,
          onDone: () {
            timer?.cancel();
            controller.close();
          },
        );
      },
      onCancel: () async {
        timer?.cancel();
        await subscription?.cancel();
      },
    );

    return controller.stream;
  }
}
