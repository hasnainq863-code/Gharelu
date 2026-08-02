import 'package:flutter/material.dart';

class AuthCheckboxRow extends StatelessWidget {
  const AuthCheckboxRow({
    required this.value,
    required this.title,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final bool value;
  final String title;
  final bool enabled;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: CheckboxListTile(
        value: value,
        enabled: enabled,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        dense: true,
        title: Text(title),
        onChanged: enabled ? onChanged : null,
      ),
    );
  }
}
