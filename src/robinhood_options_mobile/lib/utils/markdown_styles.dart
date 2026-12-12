import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:material_ui/material_ui.dart';

/// Builds a [MarkdownStyleSheet] using `material_ui`'s [ThemeData] so that
/// `flutter_markdown` does not fall back to `flutter/material.dart`'s light
/// `ThemeData.fallback()` in Dark Mode.
MarkdownStyleSheet buildThemedMarkdownStyleSheet(
  ThemeData theme, {
  TextStyle? p,
  TextStyle? h1,
  TextStyle? h2,
  TextStyle? h3,
  TextStyle? strong,
  TextStyle? blockquote,
  TextStyle? code,
  BoxDecoration? codeblockDecoration,
  BoxDecoration? blockquoteDecoration,
  TableColumnWidth? tableColumnWidth,
}) {
  final onSurface = theme.colorScheme.onSurface;
  final textTheme = theme.textTheme;
  final baseBody = (p ?? textTheme.bodyMedium ?? const TextStyle())
      .copyWith(color: onSurface);

  return MarkdownStyleSheet(
    a: TextStyle(color: theme.colorScheme.primary),
    p: baseBody,
    code: (code ??
            textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ))
        ?.copyWith(color: code?.color ?? onSurface),
    h1: (h1 ?? textTheme.headlineSmall ?? const TextStyle())
        .copyWith(color: onSurface),
    h2: (h2 ?? textTheme.titleLarge ?? const TextStyle())
        .copyWith(color: onSurface),
    h3: (h3 ?? textTheme.titleMedium ?? const TextStyle())
        .copyWith(color: onSurface),
    h4: textTheme.bodyLarge?.copyWith(color: onSurface),
    h5: textTheme.bodyMedium?.copyWith(color: onSurface),
    h6: textTheme.bodySmall?.copyWith(color: onSurface),
    em: baseBody.copyWith(fontStyle: FontStyle.italic),
    strong: strong ?? baseBody.copyWith(fontWeight: FontWeight.bold),
    del: baseBody.copyWith(decoration: TextDecoration.lineThrough),
    blockquote: blockquote ??
        baseBody.copyWith(color: theme.colorScheme.onSurfaceVariant),
    img: baseBody,
    checkbox: baseBody.copyWith(color: theme.colorScheme.primary),
    listBullet: baseBody,
    tableHead: baseBody.copyWith(fontWeight: FontWeight.w600),
    tableBody: baseBody,
    tableColumnWidth: tableColumnWidth,
    codeblockDecoration: codeblockDecoration,
    blockquoteDecoration: blockquoteDecoration,
  );
}
