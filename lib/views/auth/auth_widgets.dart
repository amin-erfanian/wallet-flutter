// Small pieces shared by the auth views (were repeated SCSS blocks in each .vue).
import 'package:flutter/material.dart';

import '../../theme/poolato_colors.dart';
import '../../theme/typography.dart';

class AuthTitle extends StatelessWidget {
  const AuthTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: space(4)),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: PoolatoTypography.bodyMedium.copyWith(color: context.palette.textOnMain20),
        ),
      );
}

class AuthLink extends StatelessWidget {
  const AuthLink(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Text(
          text,
          style: PoolatoTypography.bodySmall.copyWith(
            color: context.palette.textOnMain30,
            decoration: TextDecoration.underline,
          ),
        ),
      );
}

class AuthPage extends StatelessWidget {
  const AuthPage({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(vertical: space(6), horizontal: space(8)),
        child: AutofillGroup(child: Column(children: children)),
      );
}

/// Children separated by `gap` (CSS flex gap).
Widget gapColumn(List<Widget> children, double gap) => Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          children[i],
        ],
      ],
    );
