import 'package:flutter/material.dart';

import '../loading/servly_loading.dart';

import '../../../core/design_system/design_system.dart';

class PrimaryButton extends StatelessWidget {
  final String title;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool isLoading;
  final String? processingTitle;
  final String? semanticLabel;

  const PrimaryButton({
    super.key,
    required this.title,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.processingTitle,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final processingText =
        processingTitle ?? ServlyLoadingText.forAction(title);

    return Semantics(
      button: true,
      enabled: !isLoading,
      label: isLoading ? processingText : (semanticLabel ?? title),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: isLoading ? 0.90 : 1,
        child: SizedBox(
          width: double.infinity,
          height: 58,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              gradient: AppGradients.primary,
              boxShadow: AppShadows.blueGlow,
            ),
            child: ElevatedButton(
              onPressed: isLoading ? null : onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(17),
                ),
              ),
              child: AnimatedSwitcher(
                duration: AppAnimations.fast,
                child: isLoading
                    ? ServlyProcessingLabel(
                        key: const ValueKey<String>('processing'),
                        label: processingText,
                        icon: icon ?? Icons.auto_awesome_rounded,
                        color: Colors.white,
                      )
                    : Row(
                        key: const ValueKey<String>('content'),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          if (icon != null) ...<Widget>[
                            Icon(icon, size: 20),
                            const SizedBox(width: 9),
                          ],
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
