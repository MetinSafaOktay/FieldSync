import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import '../core/di/injection.dart';
import '../core/l10n/l10n.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/presentation/cubit/auth_cubit.dart';
import '../features/settings/presentation/cubit/locale_cubit.dart';
import 'domain/repositories/dispatch_repository.dart';
import 'presentation/board/board_cubit.dart';
import 'routes.dart';

class DispatcherApp extends StatefulWidget {
  const DispatcherApp({super.key});

  @override
  State<DispatcherApp> createState() => _DispatcherAppState();
}

class _DispatcherAppState extends State<DispatcherApp> {
  final _auth = getIt<AuthCubit>();

  /// One board for the app's lifetime, started and reset with the session
  /// (like the technician app's SyncCubit). It lives above the routes so
  /// selecting a work order, a URL change, keeps its connection and filters.
  final _board = BoardCubit(getIt<DispatchRepository>());
  late final GoRouter _router = createDispatchRouter(_auth);

  @override
  void initState() {
    super.initState();
    if (_auth.state.isAuthenticated) _board.start();
  }

  @override
  void dispose() {
    _router.dispose();
    _board.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: getIt<LocaleCubit>()),
        BlocProvider.value(value: _auth),
        BlocProvider.value(value: _board),
      ],
      child: BlocListener<AuthCubit, AuthState>(
        listenWhen: (a, b) => a.user?.id != b.user?.id,
        listener: (context, state) =>
            state.isAuthenticated ? _board.start() : _board.reset(),
        child: BlocBuilder<LocaleCubit, Locale?>(
          builder: (context, locale) => MaterialApp.router(
            onGenerateTitle: (context) => context.l10n.dispatchTitle,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            routerConfig: _router,
          ),
        ),
      ),
    );
  }
}
