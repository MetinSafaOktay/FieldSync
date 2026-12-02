import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/l10n.dart';
import '../../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../../features/settings/presentation/cubit/locale_cubit.dart';
import '../../routes.dart';
import '../board/board_cubit.dart';

/// Sections reachable from the top bar.
enum DispatchSection { board, customers, technicians }

class DispatchTopBar extends StatelessWidget implements PreferredSizeWidget {
  const DispatchTopBar({super.key, required this.current});

  final DispatchSection current;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final email = context.select((AuthCubit c) => c.state.user?.email ?? '');
    final width = MediaQuery.sizeOf(context).width;
    // Below this the menu shows icons only (labels become tooltips).
    final compact = width < 1100;
    final nav = [
      (
        DispatchSection.board,
        Icons.view_list_outlined,
        l10n.navBoard,
        DispatchRoutes.board,
      ),
      (
        DispatchSection.customers,
        Icons.business_outlined,
        l10n.navCustomers,
        DispatchRoutes.customers,
      ),
      (
        DispatchSection.technicians,
        Icons.engineering_outlined,
        l10n.techniciansSection,
        DispatchRoutes.technicians,
      ),
    ];
    return AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: 16,
      title: Row(
        children: [
          Icon(
            Icons.sync_alt_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 12),
          if (width >= 700) ...[
            Text(l10n.dispatchTitle),
            const SizedBox(width: 16),
          ],
          const _LiveBadge(),
          const SizedBox(width: 16),
          // Scrolls sideways rather than overflowing on narrow windows.
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (section, icon, label, route) in nav)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 4),
                      child: _NavButton(
                        icon: icon,
                        label: label,
                        compact: compact,
                        selected: current == section,
                        onPressed: () => context.go(route),
                      ),
                    ),
                ],
              ),
            ),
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
        if (width > 1250)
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

  // A BlocSelector rather than context.select: the board cubit is replaced
  // when the user signs in again, and the selector follows the new one.
  @override
  Widget build(BuildContext context) =>
      BlocSelector<BoardCubit, BoardState, bool>(
        selector: (state) => state.live,
        builder: _build,
      );

  Widget _build(BuildContext context, bool live) {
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
    required this.compact,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool compact;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = TextButton.styleFrom(
      backgroundColor: selected ? scheme.secondaryContainer : null,
      foregroundColor: selected
          ? scheme.onSecondaryContainer
          : scheme.onSurfaceVariant,
    );
    // Kept enabled even when selected so it doesn't look greyed out.
    if (compact) {
      return Tooltip(
        message: label,
        child: TextButton(
          style: style,
          onPressed: onPressed,
          child: Icon(icon, size: 20, semanticLabel: label),
        ),
      );
    }
    return TextButton.icon(
      style: style,
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}
