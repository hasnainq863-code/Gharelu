import 'package:flutter/material.dart';

class AuthSecondaryButton extends StatelessWidget {
  const AuthSecondaryButton({
    required this.text,
    required this.icon,
    required this.onPressed,
    this.enabled = true,
    super.key,
  });

  final String text;
  final IconData icon;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon),
      label: Text(text),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }
}
