import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import '../core/di/injection.dart';
import '../core/l10n/l10n.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/presentation/cubit/auth_cubit.dart';
import '../features/settings/presentation/cubit/locale_cubit.dart';
import '../features/sync/presentation/cubit/sync_cubit.dart';
import 'routes.dart';

class FieldSyncApp extends StatefulWidget {
  const FieldSyncApp({super.key});

  @override
  State<FieldSyncApp> createState() => _FieldSyncAppState();
}

class _FieldSyncAppState extends State<FieldSyncApp> {
  final _auth = getIt<AuthCubit>();
  final _sync = getIt<SyncCubit>();
  late final GoRouter _router = createRouter(_auth);
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _syncIfSignedIn);
    if (_auth.state.isAuthenticated) _sync.start();
  }

  void _syncIfSignedIn() {
    if (_auth.state.isAuthenticated) _sync.syncNow();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: getIt<LocaleCubit>()),
        BlocProvider.value(value: _auth),
        BlocProvider.value(value: _sync),
      ],
      child: BlocListener<AuthCubit, AuthState>(
        listenWhen: (a, b) => a.user?.id != b.user?.id,
        listener: (context, state) =>
            state.isAuthenticated ? _sync.start() : _sync.reset(),
        child: BlocBuilder<LocaleCubit, Locale?>(
          builder: (context, locale) => MaterialApp.router(
            onGenerateTitle: (context) => context.l10n.appTitle,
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
