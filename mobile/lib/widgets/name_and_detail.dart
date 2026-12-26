import 'package:flutter/material.dart';

/// A name above what there is to say about it, if there is anything.
class NameAndDetail extends StatelessWidget {
  const NameAndDetail(this.name, this.detail, {super.key});

  final String name;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final detail = this.detail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 1,
      children: [
        Text(
          name,
          style: text.bodyMedium!.copyWith(
            height: 21 / 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (detail != null)
          Text(detail, style: text.bodySmall!.copyWith(height: 18 / 13)),
      ],
    );
  }
}
