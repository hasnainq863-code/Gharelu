import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class CustomerSearchField extends StatelessWidget {
  const CustomerSearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 20,
      blur: 24,
      height: 56,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        textInputAction: TextInputAction.search,
        cursorColor: AppColors.customerPrimary,
        onChanged: onChanged,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppColors.customerTextPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 14.5,
        ),
        decoration: InputDecoration(
          hintText: 'Search for a service...',
          hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.customerTextMuted,
            fontWeight: FontWeight.w500,
            fontSize: 14.5,
          ),

          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppColors.customerPrimary,
            size: 22,
          ),

          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: onClear,
                  icon: const Icon(
                    Icons.close_rounded,
                    color: AppColors.customerTextSecondary,
                    size: 20,
                  ),
                ),

          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 17,
          ),

          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }
}
