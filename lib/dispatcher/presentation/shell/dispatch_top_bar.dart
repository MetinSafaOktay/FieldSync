import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/l10n.dart';
import '../../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../../features/settings/presentation/cubit/locale_cubit.dart';
import '../../routes.dart';
import '../board/board_cubit.dart';

/// Sections reachable from the top bar.
enum DispatchSection { board, customers }

class DispatchTopBar extends StatelessWidget implements PreferredSizeWidget {
  const DispatchTopBar({super.key, required this.current});

  final DispatchSection current;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final email = context.select((AuthCubit c) => c.state.user?.email ?? '');
    return AppBar(
      automaticallyImplyLeading: false,
      title: Row(
        children: [
          Icon(
            Icons.sync_alt_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 12),
          Text(l10n.dispatchTitle),
          const SizedBox(width: 16),
          const _LiveBadge(),
          const SizedBox(width: 24),
          _NavButton(
            icon: Icons.view_list_outlined,
            label: l10n.navBoard,
            selected: current == DispatchSection.board,
            onPressed: () => context.go(DispatchRoutes.board),
          ),
          const SizedBox(width: 4),
          _NavButton(
            icon: Icons.business_outlined,
            label: l10n.navCustomers,
            selected: current == DispatchSection.customers,
            onPressed: () => context.go(DispatchRoutes.customers),
          ),
        ],
      ),
      actions: [
        PopupMenuButton<String>(
          tooltip: l10n.languageMenu,
          icon: const Icon(Icons.translate),
          onSelected: (code) => context.read<LocaleCubit>().setLocale(
            code == 'system' ? null : Locale(code),
          ),
          itemBuilder: (_) => [
            PopupMenuItem(value: 'system', child: Text(l10n.languageSystem)),
            PopupMenuItem(value: 'en', child: Text(l10n.languageEnglish)),
            PopupMenuItem(value: 'tr', child: Text(l10n.languageTurkish)),
            PopupMenuItem(value: 'ar', child: Text(l10n.languageArabic)),
          ],
        ),
        if (MediaQuery.sizeOf(context).width > 700)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
            child: Center(
              child: Text(email, style: Theme.of(context).textTheme.bodySmall),
            ),
          ),
        IconButton(
          tooltip: l10n.signOut,
          icon: const Icon(Icons.logout),
          onPressed: () => context.read<AuthCubit>().signOut(),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    final live = context.select((BoardCubit c) => c.state.live);
    final scheme = Theme.of(context).colorScheme;
    final color = live ? Colors.green.shade600 : scheme.outline;
    return Tooltip(
      message: live
          ? context.l10n.liveConnected
          : context.l10n.liveReconnecting,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            live ? context.l10n.liveConnected : context.l10n.liveReconnecting,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextButton.icon(
      style: TextButton.styleFrom(
        backgroundColor: selected ? scheme.secondaryContainer : null,
        foregroundColor: selected
            ? scheme.onSecondaryContainer
            : scheme.onSurfaceVariant,
      ),
      // Kept enabled even when selected so it doesn't look greyed out.
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}
