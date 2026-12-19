import 'package:flutter/material.dart';

/// A glove-sized tile: big, high contrast, minimum 96 px tall.
class Tile extends StatelessWidget {
  const Tile({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.color,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      label: semanticLabel,
      button: onTap != null,
      child: Material(
        color: color ?? cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Center(
              child: FittedBox(fit: BoxFit.scaleDown, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class BigLabel extends StatelessWidget {
  const BigLabel(this.text, {super.key, this.caption, this.size = 44});
  final String text;
  final String? caption;
  final double size;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w800),
        ),
      ),
      if (caption != null)
        Text(caption!, style: Theme.of(context).textTheme.titleMedium),
    ],
  );
}
