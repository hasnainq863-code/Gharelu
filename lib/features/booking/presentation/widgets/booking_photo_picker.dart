import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class BookingPhotoPicker extends StatelessWidget {
  const BookingPhotoPicker({
    required this.photos,
    required this.onAddPressed,
    required this.onRemovePressed,
    this.maximumPhotos = 3,
    super.key,
  });

  final List<XFile> photos;
  final VoidCallback onAddPressed;
  final ValueChanged<int> onRemovePressed;
  final int maximumPhotos;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final bool canAddMore = photos.length < maximumPhotos;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // ====================================================================
        // HEADER
        // ====================================================================
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Add photos',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: Colors.white.withValues(alpha: 0.34),
                border: Border.all(color: Colors.white.withValues(alpha: 0.62)),
              ),
              child: Text(
                '${photos.length}/$maximumPhotos',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),

            const SizedBox(width: 7),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: AppColors.customerPrimary.withValues(alpha: 0.07),
              ),
              child: Text(
                'Optional',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.customerPrimary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 6),

        Text(
          'Photos help workers understand the problem before sending an offer.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.customerTextSecondary,
            fontSize: 12,
            height: 1.4,
            fontWeight: FontWeight.w500,
          ),
        ),

        const SizedBox(height: 14),

        // ====================================================================
        // PHOTO LIST
        // ====================================================================
        SizedBox(
          height: 102,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: photos.length + (canAddMore ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              if (index == photos.length) {
                return _AddPhotoButton(onPressed: onAddPressed);
              }

              return _SelectedPhoto(
                photo: photos[index],
                onRemove: () {
                  onRemovePressed(index);
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// ADD PHOTO
// ============================================================================

class _AddPhotoButton extends StatelessWidget {
  const _AddPhotoButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 102,
      height: 102,
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: 20,
        blur: 18,
        onTap: onPressed,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Container(
              width: 39,
              height: 39,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.customerPrimary.withValues(alpha: 0.08),
                border: Border.all(color: Colors.white.withValues(alpha: 0.66)),
              ),
              child: const Icon(
                Icons.add_photo_alternate_outlined,
                color: AppColors.customerPrimary,
                size: 20,
              ),
            ),

            const SizedBox(height: 7),

            Text(
              'Add photo',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.customerPrimary,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// SELECTED PHOTO
// ============================================================================

class _SelectedPhoto extends StatelessWidget {
  const _SelectedPhoto({required this.photo, required this.onRemove});

  final XFile photo;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 102,
      height: 102,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          // ==================================================================
          // GLASS PHOTO FRAME
          // ==================================================================
          Positioned.fill(
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerCard,
              radius: 20,
              blur: 12,
              animateBorder: false,
              padding: const EdgeInsets.all(3),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(17),
                child: Image.file(
                  File(photo.path),
                  width: 96,
                  height: 96,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) {
                    return Container(
                      alignment: Alignment.center,
                      color: AppColors.customerGlassBlue,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.customerTextSecondary,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

          // ==================================================================
          // REMOVE
          // ==================================================================
          Positioned(
            top: 5,
            right: 5,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 27,
                height: 27,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.customerPrimaryDeep.withValues(alpha: 0.78),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.80),
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(color: Color(0x26000000), blurRadius: 7),
                  ],
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
