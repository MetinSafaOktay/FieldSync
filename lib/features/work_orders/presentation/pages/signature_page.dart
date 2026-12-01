import 'package:flutter/material.dart';
import 'package:signature/signature.dart';

import '../../../../core/l10n/l10n.dart';

/// Width / height of signature images.
const signatureAspectRatio = 2.5;

/// Full-screen pad for the customer's signature. Pops with PNG bytes, or
/// null when cancelled.
class SignaturePage extends StatefulWidget {
  const SignaturePage({super.key});

  @override
  State<SignaturePage> createState() => _SignaturePageState();
}

class _SignaturePageState extends State<SignaturePage> {
  late final SignatureController _controller = SignatureController(
    exportBackgroundColor: Colors.white,
    onDrawEnd: () => setState(() {}),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final bytes = await _controller.toPngBytes();
    if (!mounted || bytes == null) return;
    Navigator.of(context).pop(bytes);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.signatureTitle),
        actions: [
          TextButton(
            onPressed: _controller.isEmpty
                ? null
                : () => setState(_controller.clear),
            child: Text(l10n.clear),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.signatureHint, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 12),
              const Spacer(),
              // Same proportions as the preview on the detail screen, so the
              // stored image is a wide signature, not a tall empty canvas.
              AspectRatio(
                aspectRatio: signatureAspectRatio,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: theme.colorScheme.outline),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    // Ink is drawn left to right regardless of the locale.
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Signature(
                        controller: _controller,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _controller.isEmpty ? null : _save,
                icon: const Icon(Icons.check),
                label: Text(l10n.saveSignature),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
