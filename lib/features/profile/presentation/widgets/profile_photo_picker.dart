import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class ProfilePhotoPicker extends StatelessWidget {
  const ProfilePhotoPicker({
    required this.photo,
    required this.onPickPressed,
    required this.onRemovePressed,
    this.existingPhotoUrl,
    this.isBusy = false,
    super.key,
  });

  final XFile? photo;
  final VoidCallback onPickPressed;
  final VoidCallback onRemovePressed;
  final String? existingPhotoUrl;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final existingUrl = existingPhotoUrl?.trim() ?? '';
    final hasLocalPhoto = photo != null;
    final hasExistingPhoto = existingUrl.isNotEmpty;

    return Center(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colorScheme.primaryContainer,
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.25),
                width: 3,
              ),
            ),
            child: ClipOval(
              child: hasLocalPhoto
                  ? Image.file(
                      File(photo!.path),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) {
                        return _DefaultAvatar(colorScheme: colorScheme);
                      },
                    )
                  : hasExistingPhoto
                  ? Image.network(
                      existingUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) {
                        return _DefaultAvatar(colorScheme: colorScheme);
                      },
                    )
                  : _DefaultAvatar(colorScheme: colorScheme),
            ),
          ),
          Positioned(
            right: -2,
            bottom: 2,
            child: Material(
              color: colorScheme.primary,
              shape: const CircleBorder(),
              elevation: 3,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: isBusy ? null : onPickPressed,
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: isBusy
                      ? Padding(
                          padding: const EdgeInsets.all(10),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: colorScheme.onPrimary,
                          ),
                        )
                      : Icon(
                          Icons.camera_alt_rounded,
                          size: 20,
                          color: colorScheme.onPrimary,
                        ),
                ),
              ),
            ),
          ),
          if (hasLocalPhoto)
            Positioned(
              left: -2,
              bottom: 2,
              child: Material(
                color: colorScheme.error,
                shape: const CircleBorder(),
                elevation: 3,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: isBusy ? null : onRemovePressed,
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: colorScheme.onError,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DefaultAvatar extends StatelessWidget {
  const _DefaultAvatar({required this.colorScheme});

  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Icon(Icons.person_rounded, size: 58, color: colorScheme.primary);
  }
}
