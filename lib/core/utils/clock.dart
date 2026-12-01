import 'package:injectable/injectable.dart';

/// Injectable time source so date-dependent logic can be tested.
@lazySingleton
class Clock {
  DateTime now() => DateTime.now();
}
