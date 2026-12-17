import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'charts.dart';

/// Provides the app state to every widget without an extra package.
///
/// This is a plain [InheritedWidget] rather than an [InheritedNotifier]:
/// [MyScootyApp] already rebuilds from the same notifier, and two listeners on
/// one [ChangeNotifier] can notify stale dependents while the tree is being
/// replaced.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.state, required super.child});

  final AppState state;

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.state;
  }

  static AppState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.state;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => true;
}

class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.borderRadius,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final BorderRadius? borderRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;

  void _set(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(18),
    this.color,
    this.radius = AppShapes.card,
    this.border,
    this.flat = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius;
  final BorderSide? border;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    final surfaces = context.surfaces;
    final filled = color == null && !flat;
    final content = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: filled
            ? surfaces.card
            : color ??
                  (flat
                      ? context.colors.surface
                      : context.colors.surfaceContainerLow),
        borderRadius: BorderRadius.circular(radius),
        border: Border.fromBorderSide(
          border ??
              BorderSide(
                color: dark
                    ? Colors.white.withValues(alpha: 0.07)
                    : context.colors.outlineVariant.withValues(alpha: 0.9),
              ),
        ),
        boxShadow: filled
            ? [
                BoxShadow(
                  color: surfaces.glow.withValues(alpha: dark ? 0.16 : 0.10),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.28 : 0.035),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: child,
    );
    if (onTap == null) return content;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(radius),
      child: content,
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, right: 2, bottom: 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
              color: context.surfaces.accent,
              borderRadius: BorderRadius.circular(100),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleMedium!.copyWith(
                color: context.colors.onSurface,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class AppTopBar extends StatelessWidget {
  const AppTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing = const [],
    this.large = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> trailing;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      (large
                              ? context.text.headlineLarge
                              : context.text.headlineSmall)!
                          .copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                          ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall!.copyWith(
                        color: context.colors.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ...trailing.map(
            (widget) =>
                Padding(padding: const EdgeInsets.only(left: 6), child: widget),
          ),
        ],
      ),
    );
  }
}

/// A whole-screen scaffold used by every tab: safe-area top bar plus a
/// width-capped scroll area.
class AppScreen extends StatelessWidget {
  const AppScreen({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.leading,
    this.trailing = const [],
    this.largeTitle = false,
    this.fab,
    this.scrollController,
    this.topPadding = 4,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> trailing;
  final bool largeTitle;
  final List<Widget> children;
  final Widget? fab;
  final ScrollController? scrollController;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.surfaces.canvas,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: fab,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              AppTopBar(
                title: title,
                subtitle: subtitle,
                leading: leading,
                trailing: trailing,
                large: largeTitle,
              ),
              Expanded(
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context)
                      .copyWith(overscroll: false),
                  child: ListView(
                    controller: scrollController,
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.margin,
                      topPadding,
                      AppSpacing.margin,
                      120 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: AppSpacing.maxWidth,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: children,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Gap extends StatelessWidget {
  const Gap(this.height, {super.key});
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(height: height);
}

class ConnectionChip extends StatelessWidget {
  const ConnectionChip({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final (label, icon, attention) = switch (state.linkPhase) {
      LinkPhase.connecting => (
        state.reconnecting ? 'Reconnecting' : 'Connecting',
        Icons.bluetooth_searching,
        false,
      ),
      LinkPhase.ready =>
        state.linkLive
            ? ('Live', Icons.bluetooth_connected, false)
            : ('Connected', Icons.bluetooth_connected, true),
      LinkPhase.idle => (
        'Offline',
        Icons.bluetooth_disabled,
        state.linkError != null,
      ),
    };
    final live = state.linkPhase == LinkPhase.ready && state.linkLive;
    final fg = live
        ? context.surfaces.onAccent
        : (attention
              ? context.semantic.warning
              : context.colors.onSurfaceVariant);
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: live
              ? context.surfaces.accent
              : context.colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppShapes.chip),
          border: Border.all(
            color: live
                ? Colors.transparent
                : context.colors.outlineVariant.withValues(alpha: 0.8),
          ),
          boxShadow: live
              ? [
                  BoxShadow(
                    color: context.surfaces.glow.withValues(alpha: 0.45),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (state.linkPhase == LinkPhase.connecting)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: fg),
              )
            else
              Icon(icon, size: 15, color: fg),
            const SizedBox(width: 6),
            Text(
              label,
              style: context.text.labelMedium!.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared "can I make it?" pill for the navigation surfaces.
class RangeVerdictChip extends StatelessWidget {
  const RangeVerdictChip({super.key, required this.verdict});

  final RangeVerdict? verdict;

  @override
  Widget build(BuildContext context) {
    final value = verdict;
    if (value == null) return const SizedBox.shrink();
    final (background, foreground, icon) = switch (value.level) {
      RangeLevel.ok => (
        context.colors.primaryContainer,
        context.colors.onPrimaryContainer,
        Icons.check_circle_outline,
      ),
      RangeLevel.tight => (
        context.semantic.warningContainer,
        context.semantic.onWarningContainer,
        Icons.warning_amber,
      ),
      RangeLevel.short => (
        context.colors.errorContainer,
        context.colors.onErrorContainer,
        Icons.error_outline,
      ),
    };
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppShapes.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: foreground),
          const SizedBox(width: 6),
          Text(
            value.label,
            style: context.text.labelMedium!.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Value + unit + optional note used inside chips and tiles.
class StatChip extends StatelessWidget {
  const StatChip({
    super.key,
    required this.icon,
    required this.value,
    this.unit,
    this.note,
    this.onTap,
    this.tone,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String value;
  final String? unit;
  final String? note;
  final VoidCallback? onTap;
  final Color? tone;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final accent = tone ?? context.colors.onSurfaceVariant;
    final content = Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: background ?? context.colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppShapes.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 8),
          Text(
            value,
            style: context.text.labelLarge!.copyWith(
              color: foreground ?? context.colors.onSurface,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (unit != null) ...[
            const SizedBox(width: 3),
            Text(
              unit!,
              style: context.text.labelMedium!.copyWith(
                color: foreground ?? context.colors.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          if (note != null) ...[
            const SizedBox(width: 5),
            Text(
              note!,
              style: context.text.labelSmall!.copyWith(
                color: (foreground ?? context.colors.onSurfaceVariant)
                    .withValues(alpha: 0.8),
              ),
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return content;
    return Pressable(onTap: onTap, child: content);
  }
}

enum MetricTone { neutral, primary, tertiary, warning, error }

class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.unit,
    this.note,
    this.onTap,
    this.tone,
    this.stale = false,
    this.loading = false,
    this.hero = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? unit;
  final String? note;
  final VoidCallback? onTap;
  final MetricTone? tone;
  final bool stale;
  final bool loading;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    final accent = switch (tone) {
      MetricTone.primary => context.colors.primary,
      MetricTone.tertiary => context.colors.tertiary,
      MetricTone.warning => context.semantic.warning,
      MetricTone.error => context.colors.error,
      _ => context.colors.onSurfaceVariant,
    };
    final content = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.surfaces.card,
        borderRadius: BorderRadius.circular(AppShapes.tile),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.07)
              : context.colors.outlineVariant.withValues(alpha: 0.85),
        ),
        boxShadow: [
          BoxShadow(
            color: context.surfaces.glow.withValues(alpha: dark ? 0.10 : 0.06),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: dark ? 0.22 : 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: accent),
              ),
              const Spacer(),
              if (note != null)
                Flexible(
                  child: Text(
                    note!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: context.text.labelSmall!.copyWith(
                      color: context.colors.onSurfaceVariant.withValues(
                        alpha: 0.85,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (loading)
            _Skeleton(width: 62, height: 26)
          else
            ValueUnit(
              value: value,
              unit: unit,
              valueStyle:
                  (hero
                          ? context.text.headlineLarge
                          : context.text.headlineMedium)!
                      .copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
              unitStyle: context.text.titleSmall,
              color: stale ? context.colors.onSurfaceVariant : null,
              unitColor: stale ? context.colors.onSurfaceVariant : null,
            ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall!.copyWith(
              color: context.colors.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return Pressable(onTap: onTap, child: content);
  }
}

class _Skeleton extends StatefulWidget {
  const _Skeleton({required this.width, required this.height});
  final double width;
  final double height;

  @override
  State<_Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<_Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.35, end: 0.75).animate(_controller),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: context.colors.onSurface.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }
}

class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      final left = children[i];
      final right = i + 1 < children.length ? children[i + 1] : null;
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: left),
              const SizedBox(width: 12),
              Expanded(child: right ?? const SizedBox()),
            ],
          ),
        ),
      );
      if (i + 2 < children.length) rows.add(const Gap(12));
    }
    return Column(children: rows);
  }
}

class ListGroup extends StatelessWidget {
  const ListGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      rows.add(children[i]);
      if (i != children.length - 1) {
        rows.add(
          Divider(
            height: 1,
            indent: 60,
            color: context.colors.outlineVariant.withValues(
              alpha: dark ? 0.35 : 0.6,
            ),
          ),
        );
      }
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.surfaces.surface,
        borderRadius: BorderRadius.circular(AppShapes.tile),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.07)
              : context.colors.outlineVariant.withValues(alpha: 0.85),
        ),
        boxShadow: [
          BoxShadow(
            color: context.surfaces.glow.withValues(alpha: dark ? 0.09 : 0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(children: rows),
      ),
    );
  }
}

class IconCircle extends StatelessWidget {
  const IconCircle({
    super.key,
    required this.icon,
    this.color,
    this.background,
    this.size = 40,
    this.iconSize = 20,
  });

  final IconData icon;
  final Color? color;
  final Color? background;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? context.colors.secondaryContainer,
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: iconSize,
        color: color ?? context.colors.onSecondaryContainer,
      ),
    );
  }
}

class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.supporting,
    this.icon,
    this.leading,
    this.trailing,
    this.onTap,
    this.trailingText,
    this.iconTone,
    this.iconBackground,
    this.iconColor,
    this.supportingColor,
    this.titleColor,
  });

  final String title;
  final String? supporting;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  final String? trailingText;
  final VoidCallback? onTap;
  final Color? iconTone;
  final Color? iconBackground;
  final Color? iconColor;
  final Color? supportingColor;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (leading != null)
            leading!
          else if (icon != null)
            IconCircle(
              icon: icon!,
              background: iconBackground,
              color: iconColor ?? iconTone,
            ),
          if (leading != null || icon != null) const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyLarge!.copyWith(color: titleColor),
                ),
                if (supporting != null && supporting!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      supporting!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyMedium!.copyWith(
                        color:
                            supportingColor ?? context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (trailingText != null)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(
                trailingText!,
                style: context.text.bodyMedium!.copyWith(
                  color: context.colors.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.supporting,
    this.icon,
    this.iconTone,
  });

  final String title;
  final String? supporting;
  final IconData? icon;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color? iconTone;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          if (icon != null) ...[
            IconCircle(icon: icon!, color: iconTone),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.bodyLarge),
                if (supporting != null)
                  Text(
                    supporting!,
                    style: context.text.bodySmall!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class Segmented extends StatelessWidget {
  const Segmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.height = 44,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.surfaces.surface,
        borderRadius: BorderRadius.circular(AppShapes.button),
        border: Border.all(
          color: context.colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Row(
        children: List.generate(labels.length, (index) {
          final isSelected = index == selected;
          return Expanded(
            child: Pressable(
              onTap: () => onChanged(index),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected
                      ? context.surfaces.accent
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppShapes.button),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: context.surfaces.glow.withValues(
                              alpha: 0.45,
                            ),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  labels[index],
                  style: context.text.labelLarge!.copyWith(
                    color: isSelected
                        ? context.surfaces.onAccent
                        : context.colors.onSurfaceVariant,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 20 : 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 34, color: context.colors.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(title, style: context.text.titleMedium),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

/// The MyScooty mark: a lightning-shaped energy bolt over a sweeping road,
/// painted on the current accent colour. The mark eases in once when it
/// first appears and follows the selected colour theme.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeOutBack,
      builder: (context, t, child) {
        final scale = 0.82 + 0.18 * t;
        return Transform.scale(
          scale: scale,
          child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
        );
      },
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: surfaces.accent,
          borderRadius: BorderRadius.circular(size * 0.3),
          boxShadow: [
            BoxShadow(
              color: surfaces.glow.withValues(alpha: 0.45),
              blurRadius: size * 0.34,
              offset: Offset(0, size * 0.10),
            ),
          ],
        ),
        child: CustomPaint(
          painter: _MarkPainter(
            color: surfaces.onAccent,
            accent: Colors.white.withValues(alpha: 0.82),
          ),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.color, required this.accent});
  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // A sweeping road behind the bolt.
    final road = Paint()
      ..color = accent.withValues(alpha: 0.30)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(w * 0.16, h * 0.82)
      ..cubicTo(w * 0.38, h * 0.66, w * 0.60, h * 0.86, w * 0.84, h * 0.62)
      ..cubicTo(w * 0.94, h * 0.52, w * 0.88, h * 0.34, w * 0.74, h * 0.30);
    canvas.drawPath(path, road);

    // Road dashes.
    final dash = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.022
      ..strokeCap = StrokeCap.round;
    final metrics = path.computeMetrics();
    for (final metric in metrics) {
      var distance = 0.0;
      while (distance < metric.length) {
        final start = metric.getTangentForOffset(distance);
        final end = metric.getTangentForOffset(
          (distance + w * 0.06).clamp(0, metric.length),
        );
        if (start != null && end != null) {
          canvas.drawLine(start.position, end.position, dash);
        }
        distance += w * 0.12;
      }
    }

    // The energy bolt.
    final bolt = Path()
      ..moveTo(w * 0.55, h * 0.20)
      ..lineTo(w * 0.34, h * 0.53)
      ..lineTo(w * 0.47, h * 0.53)
      ..lineTo(w * 0.42, h * 0.80)
      ..lineTo(w * 0.66, h * 0.43)
      ..lineTo(w * 0.52, h * 0.43)
      ..close();
    canvas.drawPath(
      bolt,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.color != color || old.accent != accent;
}

// ---------------------------------------------------------------- explanation sheet

class ExplainRow {
  const ExplainRow(this.label, this.value, {this.note});
  final String label;
  final String value;
  final String? note;
}

class ExplainData {
  const ExplainData({
    required this.icon,
    required this.title,
    required this.value,
    this.unit,
    this.note,
    required this.meaning,
    this.rows = const [],
    this.spark = const [],
    this.historyLabel,
    this.onHistory,
    this.detail,
  });

  final IconData icon;
  final String title;
  final String value;
  final String? unit;
  final String? note;
  final String meaning;
  final List<ExplainRow> rows;
  final List<double> spark;
  final String? historyLabel;
  final VoidCallback? onHistory;
  final Widget? detail;
}

Future<void> showExplain(BuildContext context, ExplainData data) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _ExplainSheet(data: data),
  );
}

class _ExplainSheet extends StatelessWidget {
  const _ExplainSheet({required this.data});
  final ExplainData data;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            IconCircle(
              icon: data.icon,
              size: 48,
              iconSize: 24,
              background: context.colors.secondaryContainer,
              color: context.colors.onSecondaryContainer,
            ),
            const SizedBox(height: 14),
            Text(data.title, style: context.text.titleLarge),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  data.value,
                  style: emphasized(context.text.displayMedium!),
                ),
                if (data.unit != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    data.unit!,
                    style: context.text.titleLarge!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
                if (data.note != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    data.note!,
                    style: context.text.bodyMedium!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(
              data.meaning,
              style: context.text.bodyLarge!.copyWith(
                color: context.colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            if (data.detail != null) ...[
              const SizedBox(height: 16),
              data.detail!,
            ],
            if (data.rows.isNotEmpty) ...[
              const SizedBox(height: 16),
              for (final row in data.rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              row.label,
                              style: context.text.bodyMedium!.copyWith(
                                color: context.colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Text(
                            row.value,
                            style: context.text.bodyLarge!.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (row.note != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            row.note!,
                            style: context.text.bodySmall!.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
            if (data.spark.length > 1) ...[
              const SizedBox(height: 12),
              Text(
                'Last 24 hours',
                style: context.text.labelMedium!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Sparkline(values: data.spark),
            ],
            if (data.onHistory != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  data.onHistory!();
                },
                icon: const Icon(Icons.history, size: 18),
                label: Text(data.historyLabel ?? 'History'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A primary action filled with the static accent colour.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = 52,
    this.expand = true,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final surfaces = context.surfaces;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : 0.5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surfaces.accent,
          borderRadius: BorderRadius.circular(AppShapes.button),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: surfaces.glow.withValues(alpha: 0.45),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: surfaces.onAccent,
            minimumSize: Size(expand ? double.infinity : 48, height),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppShapes.button),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 19),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: context.text.titleMedium!.copyWith(
                  color: surfaces.onAccent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tonal, pill-shaped action used for secondary buttons.
class TonalButton extends StatelessWidget {
  const TonalButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.dense = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
        Text(label),
      ],
    );
    return FilledButton.tonal(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: context.colors.secondaryContainer,
        foregroundColor: context.colors.onSecondaryContainer,
        minimumSize: Size(48, dense ? 40 : 48),
        padding: EdgeInsets.symmetric(horizontal: dense ? 16 : 20),
        textStyle: context.text.labelLarge,
      ),
      child: child,
    );
  }
}
