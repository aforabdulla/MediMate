import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';

/// The MediMate mark: a gradient rounded tile with a white cross.
class MediMateMark extends StatelessWidget {
  const MediMateMark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: [
          BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: size * 0.4, offset: Offset(0, size * 0.12)),
        ],
      ),
      child: Icon(Icons.add_rounded, color: Colors.white, size: size * 0.78),
    );
  }
}

/// MediMate logo: mark + wordmark.
class MediMateLogo extends StatelessWidget {
  const MediMateLogo({super.key, this.size = 26});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MediMateMark(size: size * 1.3),
        SizedBox(width: size * 0.35),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: 'Medi', style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800, fontSize: size)),
            TextSpan(text: 'Mate', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800, fontSize: size)),
          ]),
        ),
      ],
    );
  }
}

/// Shrinks slightly while pressed, for a tactile feel.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.97});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap != null && v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Frosted-glass card: translucent white, bright edge, soft shadow.
/// Set [blur] for surfaces that float over other content.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.color,
    this.gradient,
    this.radius = 24,
    this.blur = false,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  final Gradient? gradient;
  final double radius;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    Widget surface = Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(
          color: gradient == null ? (color?.withValues(alpha: 0.9) ?? AppColors.glass) : null,
          gradient: gradient,
          borderRadius: r,
          border: Border.all(
            color: gradient == null ? AppColors.glassBorder : Colors.white.withValues(alpha: 0.25),
            width: 1.2,
          ),
        ),
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          borderRadius: r,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    if (blur) {
      surface = ClipRRect(
        borderRadius: r,
        child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: surface),
      );
    }
    return Pressable(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          boxShadow: [
            BoxShadow(
              color: (gradient != null ? AppColors.primary : const Color(0xFF3A4A80)).withValues(alpha: gradient != null ? 0.28 : 0.07),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: surface,
      ),
    );
  }
}

/// Icon in a soft rounded square.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color = AppColors.primary, this.size = 44, this.background});
  final IconData icon;
  final Color color;
  final double size;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, color: color, size: size * 0.52),
    );
  }
}

/// Circular progress ring that animates to [value], with a label inside.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    required this.center,
    this.caption,
    this.size = 110,
    this.stroke = 11,
    this.color = AppColors.primary,
    this.onDark = false,
  });
  final double value;
  final String center;
  final String? caption;
  final double size;
  final double stroke;
  final Color color;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) => CustomPaint(
          painter: _RingPainter(v, stroke, onDark ? Colors.white : color, onDark),
          child: child,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(center,
                  style: TextStyle(
                    fontSize: size * 0.21,
                    fontWeight: FontWeight.w800,
                    color: onDark ? Colors.white : AppColors.ink,
                  )),
              if (caption != null)
                Text(caption!,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: size * 0.088, color: onDark ? Colors.white70 : AppColors.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.stroke, this.color, this.onDark);
  final double value;
  final double stroke;
  final Color color;
  final bool onDark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(stroke / 2);
    final bg = Paint()
      ..color = onDark ? Colors.white.withValues(alpha: 0.22) : color.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(r, 0, math.pi * 2, false, bg);
    if (value <= 0) return;
    final fg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    if (onDark) {
      fg.color = color;
    } else {
      fg.shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [color.withValues(alpha: 0.75), color],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(r);
    }
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value, false, fg);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}

/// Small coloured pill: "Taken", "Pending", "Missed", "Due Now"...
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, required this.color, required this.background, this.icon});
  final String label;
  final Color color;
  final Color background;
  final IconData? icon;

  factory StatusChip.patient(DoseStatus s) =>
      StatusChip(s.label, color: s.color, background: s.soft, icon: _iconFor(s, false));
  factory StatusChip.guardian(DoseStatus s) =>
      StatusChip(s.guardianLabel, color: s.guardianColor, background: s.guardianSoft, icon: _iconFor(s, true));

  static IconData _iconFor(DoseStatus s, bool guardian) => switch (s) {
        DoseStatus.taken => Icons.check_rounded,
        DoseStatus.missed => Icons.close_rounded,
        DoseStatus.dueNow => guardian ? Icons.schedule_rounded : Icons.notifications_active_rounded,
        DoseStatus.upcoming => Icons.schedule_rounded,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: 4)],
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// Status dot/icon used in progress lists and timelines.
class StatusIcon extends StatelessWidget {
  const StatusIcon(this.status, {super.key, this.guardian = false, this.size = 22});
  final DoseStatus status;
  final bool guardian;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color) = switch (status) {
      DoseStatus.taken => (Icons.check_circle_rounded, AppColors.taken),
      DoseStatus.missed => (Icons.cancel_rounded, AppColors.missed),
      DoseStatus.dueNow => (Icons.radio_button_checked_rounded, guardian ? AppColors.pending : AppColors.primary),
      DoseStatus.upcoming => (Icons.radio_button_unchecked_rounded, const Color(0xFFB8BFD0)),
    };
    return Icon(icon, color: color, size: size);
  }
}

/// Rounded-square pill icon tinted per medicine.
class MedIcon extends StatelessWidget {
  const MedIcon(this.medicine, {super.key, this.size = 46, this.highlight = false});
  final Medicine medicine;
  final double size;
  final bool highlight;

  static IconData iconFor(String form) => switch (form) {
        'Syrup' => Icons.local_drink_rounded,
        'Injection' => Icons.vaccines_rounded,
        'Drops' => Icons.water_drop_rounded,
        'Inhaler' => Icons.air_rounded,
        'Cream' => Icons.spa_rounded,
        'Capsule' => Icons.medication_liquid_rounded,
        _ => Icons.medication_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = AppColors.tintFor(medicine.name);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: highlight ? null : bg,
        gradient: highlight ? AppColors.brandGradient : null,
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(iconFor(medicine.form), color: highlight ? Colors.white : fg, size: size * 0.52),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.profile, {super.key, this.size = 48});
  final Profile? profile;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppColors.brandGradient,
        border: Border.all(color: Colors.white, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(
        profile?.initials ?? '?',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.36),
      ),
    );
  }
}

/// Person card: avatar, name, role and phone.
class PersonCard extends StatelessWidget {
  const PersonCard({super.key, required this.profile, required this.role, this.onTap, this.trailing});
  final Profile? profile;
  final String role;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Avatar(profile, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(role.toUpperCase(),
                    style: const TextStyle(
                        color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                const SizedBox(height: 2),
                Text(profile?.displayName ?? 'Waiting to join…',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                if (profile?.phone != null) ...[
                  const SizedBox(height: 2),
                  Text(profile!.phone!, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ],
              ],
            ),
          ),
          ?trailing,
          if (onTap != null && trailing == null) const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}

/// Round call button used next to people.
class CallButton extends StatelessWidget {
  const CallButton({super.key, required this.onPressed, this.tooltip = 'Call'});
  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onPressed,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: AppColors.taken.withValues(alpha: 0.14), shape: BoxShape.circle),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: Tooltip(message: tooltip, child: const Icon(Icons.call_rounded, color: AppColors.taken)),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Row(
        children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          ?action,
        ],
      ),
    );
  }
}

/// Big screen heading used at the top of tab pages.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (subtitle != null)
                  Text(subtitle!, style: const TextStyle(color: AppColors.muted, fontSize: 14, fontWeight: FontWeight.w500)),
                Text(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.2)),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Glass illustration bubble used on onboarding and empty screens.
class IllustrationBubble extends StatelessWidget {
  const IllustrationBubble(this.icon, {super.key, this.size = 120});
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.55),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.15), blurRadius: 30, offset: const Offset(0, 12))],
      ),
      alignment: Alignment.center,
      child: Container(
        width: size * 0.62,
        height: size * 0.62,
        decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(size * 0.2)),
        child: Icon(icon, color: Colors.white, size: size * 0.34),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      child: Column(
        children: [
          IllustrationBubble(icon, size: 96),
          const SizedBox(height: 18),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.4)),
          ],
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}

/// Banner shown while offline or while ticks are waiting to sync (4.4).
class SyncBanner extends StatelessWidget {
  const SyncBanner({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    if (!state.offline && state.pendingSync == 0) return const SizedBox.shrink();
    final text = state.offline
        ? 'Offline. ${state.pendingSync > 0 ? '${state.pendingSync} change(s) will sync when you reconnect.' : 'Showing saved data.'}'
        : 'Syncing ${state.pendingSync} change(s)…';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        color: AppColors.pendingSoft,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(state.offline ? Icons.cloud_off_rounded : Icons.sync_rounded, size: 20, color: AppColors.pending),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- navigation

class GlassNavItem {
  const GlassNavItem(this.icon, this.label, {this.badge = 0});
  final IconData icon;
  final String label;
  final int badge;
}

/// Floating frosted-glass bottom bar. The selected tab grows into a
/// gradient pill with its label; the others show just their icon.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({super.key, required this.items, required this.index, required this.onChanged});
  final List<GlassNavItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  /// Space to leave at the bottom of scrolling content.
  static const contentPadding = 112.0;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(color: const Color(0xFF2A3B7A).withValues(alpha: 0.16), blurRadius: 30, offset: const Offset(0, 12)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              height: 70,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Colors.white, width: 1.2),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (var i = 0; i < items.length; i++)
                    _NavButton(
                      item: items[i],
                      selected: i == index,
                      onTap: () {
                        if (i != index) HapticFeedback.selectionClick();
                        onChanged(i);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.selected, required this.onTap});
  final GlassNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(item.icon, size: 24, color: selected ? Colors.white : AppColors.muted);
    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(horizontal: selected ? 18 : 14, vertical: 12),
          decoration: BoxDecoration(
            gradient: selected ? AppColors.brandGradient : null,
            borderRadius: BorderRadius.circular(22),
            boxShadow: selected
                ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6))]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              item.badge > 0 ? Badge(label: Text('${item.badge}'), child: icon) : icon,
              AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: selected
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(item.label,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ helpers

void showMessage(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(
        children: [
          Icon(error ? Icons.error_rounded : Icons.check_circle_rounded, color: Colors.white, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
      backgroundColor: error ? AppColors.missed : AppColors.ink,
    ));
}

/// Runs [action], shows errors as a snackbar. Returns true on success.
Future<bool> runGuarded(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) showMessage(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, AppState.friendlyError(e), error: true);
    return false;
  }
}

/// 2.4 / 3.4 Phone call through the device dialer.
Future<void> callNumber(BuildContext context, String? phone, {String who = 'this person'}) async {
  if (phone == null || phone.trim().isEmpty) {
    showMessage(context, 'No phone number saved for $who.', error: true);
    return;
  }
  final uri = Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^0-9+]'), ''));
  if (!await launchUrl(uri) && context.mounted) {
    showMessage(context, 'Could not start a call on this device.', error: true);
  }
}

Future<bool> confirm(BuildContext context, String title, String message, {String ok = 'Yes', bool danger = false}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      content: Text(message, style: const TextStyle(color: AppColors.muted, height: 1.4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          style: TextButton.styleFrom(foregroundColor: AppColors.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          style: FilledButton.styleFrom(
            minimumSize: const Size(96, 44),
            backgroundColor: danger ? AppColors.missed : AppColors.primary,
          ),
          child: Text(ok),
        ),
      ],
    ),
  );
  return result ?? false;
}
