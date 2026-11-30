import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Look of the default screens. Every field left null follows the host theme.
class VfTheme {
  const VfTheme({
    this.logo,
    this.backgroundColor,
    this.textColor,
    this.accentColor,
    this.onAccentColor,
    this.titleStyle,
    this.messageStyle,
    this.buttonTextStyle,
  });

  /// Shown above the title of every default screen.
  final Widget? logo;
  final Color? backgroundColor;
  final Color? textColor;
  final Color? accentColor;
  final Color? onAccentColor;
  final TextStyle? titleStyle;
  final TextStyle? messageStyle;
  final TextStyle? buttonTextStyle;
}

/// A [VfTheme] with the host theme filled in.
class VfResolvedTheme {
  const VfResolvedTheme({
    required this.logo,
    required this.backgroundColor,
    required this.textColor,
    required this.accentColor,
    required this.onAccentColor,
    required this.titleStyle,
    required this.messageStyle,
    required this.buttonTextStyle,
  });

  final Widget? logo;
  final Color backgroundColor;
  final Color textColor;
  final Color accentColor;
  final Color onAccentColor;
  final TextStyle titleStyle;
  final TextStyle messageStyle;
  final TextStyle buttonTextStyle;

  /// True when the host app is a `CupertinoApp` (no Material localizations).
  static bool hostIsMaterial(BuildContext context) =>
      Localizations.of<MaterialLocalizations>(context, MaterialLocalizations) != null;

  /// Background used behind host content while the scope holds it.
  static Color hostBackground(BuildContext context) => hostIsMaterial(context)
      ? Theme.of(context).scaffoldBackgroundColor
      : CupertinoTheme.of(context).scaffoldBackgroundColor;

  factory VfResolvedTheme.of(BuildContext context, VfTheme? theme) {
    final Color background;
    final Color text;
    final Color accent;
    final Color onAccent;
    final TextStyle title;
    final TextStyle message;
    final TextStyle button;
    if (hostIsMaterial(context)) {
      final data = Theme.of(context);
      background = data.scaffoldBackgroundColor;
      text = data.colorScheme.onSurface;
      accent = data.colorScheme.primary;
      onAccent = data.colorScheme.onPrimary;
      title = data.textTheme.headlineSmall ?? const TextStyle(fontSize: 24);
      message = data.textTheme.bodyLarge ?? const TextStyle(fontSize: 16);
      button = data.textTheme.labelLarge ?? const TextStyle(fontSize: 14);
    } else {
      final data = CupertinoTheme.of(context);
      background = data.scaffoldBackgroundColor;
      text = data.textTheme.textStyle.color ?? const Color(0xFF000000);
      accent = data.primaryColor;
      onAccent = data.primaryContrastingColor;
      title = data.textTheme.navLargeTitleTextStyle.copyWith(fontSize: 24);
      message = data.textTheme.textStyle;
      button = data.textTheme.textStyle.copyWith(fontWeight: FontWeight.w600);
    }
    final resolvedText = theme?.textColor ?? text;
    return VfResolvedTheme(
      logo: theme?.logo,
      backgroundColor: theme?.backgroundColor ?? background,
      textColor: resolvedText,
      accentColor: theme?.accentColor ?? accent,
      onAccentColor: theme?.onAccentColor ?? onAccent,
      titleStyle: (theme?.titleStyle ?? title).copyWith(
        color: theme?.titleStyle?.color ?? resolvedText,
      ),
      messageStyle: (theme?.messageStyle ?? message).copyWith(
        color: theme?.messageStyle?.color ?? resolvedText,
      ),
      buttonTextStyle: theme?.buttonTextStyle ?? button,
    );
  }
}
