import 'dart:ui';

import 'package:bloc_test/bloc_test.dart';
import 'package:fieldsync/features/settings/presentation/cubit/locale_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('follows the system locale by default', () {
    expect(LocaleCubit(prefs).state, isNull);
  });

  test('restores a saved locale', () async {
    await prefs.setString('app_locale', 'ar');
    expect(LocaleCubit(prefs).state, const Locale('ar'));
  });

  test('ignores an unsupported saved locale', () async {
    await prefs.setString('app_locale', 'xx');
    expect(LocaleCubit(prefs).state, isNull);
  });

  blocTest<LocaleCubit, Locale?>(
    'persists the chosen locale and clears it on reset',
    build: () => LocaleCubit(prefs),
    act: (cubit) async {
      await cubit.setLocale(const Locale('tr'));
      expect(prefs.getString('app_locale'), 'tr');
      await cubit.setLocale(null);
    },
    expect: () => [const Locale('tr'), null],
    verify: (_) => expect(prefs.getString('app_locale'), isNull),
  );
}
