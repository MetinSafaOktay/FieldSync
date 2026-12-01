import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';

/// Small marker for data that only exists on this device so far.
class PendingSyncIcon extends StatelessWidget {
  const PendingSyncIcon({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: context.l10n.pendingSync,
      child: Icon(
        Icons.cloud_upload_outlined,
        size: size,
        color: Theme.of(context).colorScheme.tertiary,
        semanticLabel: context.l10n.pendingSync,
      ),
    );
  }
}
