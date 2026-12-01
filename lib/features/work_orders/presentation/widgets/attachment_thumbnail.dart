import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/files/local_file_store.dart';
import '../../../../core/files/remote_file_store.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../sync/presentation/widgets/pending_sync_icon.dart';
import '../../domain/entities/work_order.dart';

/// Shows an attachment from the device when it is there, otherwise from
/// storage through a short-lived signed URL (needs a connection).
class AttachmentThumbnail extends StatefulWidget {
  const AttachmentThumbnail({
    required this.attachment,
    this.fit = BoxFit.cover,
    super.key,
  });

  final WorkOrderAttachment attachment;

  /// Photos fill their tile; signatures must never be cropped.
  final BoxFit fit;

  @override
  State<AttachmentThumbnail> createState() => _AttachmentThumbnailState();
}

sealed class _Source {}

final class _LocalSource extends _Source {
  _LocalSource(this.file);
  final File file;
}

final class _RemoteSource extends _Source {
  _RemoteSource(this.url);
  final String url;
}

class _AttachmentThumbnailState extends State<AttachmentThumbnail> {
  late Future<_Source?> _source = _resolve();

  @override
  void didUpdateWidget(AttachmentThumbnail old) {
    super.didUpdateWidget(old);
    if (old.attachment.localPath != widget.attachment.localPath ||
        old.attachment.storagePath != widget.attachment.storagePath) {
      _source = _resolve();
    }
  }

  Future<_Source?> _resolve() async {
    final a = widget.attachment;
    try {
      if (a.localPath != null) {
        final file = await getIt<LocalFileStore>().file(a.localPath!);
        if (await file.exists()) return _LocalSource(file);
      }
      return _RemoteSource(
        await getIt<RemoteFileStore>().signedUrl(a.storagePath),
      );
    } catch (_) {
      return null; // Offline and not on this device.
    }
  }

  Widget _image(_Source source, BoxFit fit) => switch (source) {
    _LocalSource(:final file) => Image.file(file, fit: fit),
    _RemoteSource(:final url) => Image.network(
      url,
      fit: fit,
      errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image)),
    ),
  };

  void _open(_Source source) => showDialog<void>(
    context: context,
    builder: (context) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(child: _image(source, BoxFit.contain)),
          ),
          PositionedDirectional(
            top: 8,
            end: 8,
            child: SafeArea(
              child: IconButton.filledTonal(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder<_Source?>(
      future: _source,
      builder: (context, snap) {
        final source = snap.data;
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Material(
            color: scheme.surfaceContainerHighest,
            child: InkWell(
              onTap: source == null ? null : () => _open(source),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (source != null)
                    _image(source, widget.fit)
                  else if (snap.connectionState == ConnectionState.done)
                    Center(
                      child: Icon(
                        Icons.cloud_off_outlined,
                        color: scheme.outline,
                        semanticLabel: context.l10n.offline,
                      ),
                    ),
                  if (widget.attachment.isPending)
                    PositionedDirectional(
                      top: 4,
                      end: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          shape: BoxShape.circle,
                        ),
                        child: const Padding(
                          padding: EdgeInsets.all(3),
                          child: PendingSyncIcon(size: 14),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
