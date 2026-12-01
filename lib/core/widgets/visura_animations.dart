import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

enum VisuraTransitionType { fadeScale, slideRight, slideUp }

/// Transisi halaman ringan berbasis GPU
class VisuraRoute<T> extends PageRouteBuilder<T> {
  VisuraRoute({
    required Widget page,
    VisuraTransitionType type = VisuraTransitionType.slideRight,
    Duration duration = const Duration(milliseconds: 240),
    Duration reverseDuration = const Duration(milliseconds: 200),
  }) : super(
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionDuration: duration,
          reverseTransitionDuration: reverseDuration,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutQuart,
              reverseCurve: Curves.easeInCubic,
            );

            switch (type) {
              case VisuraTransitionType.fadeScale:
                return FadeTransition(
                  opacity: curved,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
                    child: child,
                  ),
                );
              case VisuraTransitionType.slideUp:
                return SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.14),
                    end: Offset.zero,
                  ).animate(curved),
                  child: child,
                );
              case VisuraTransitionType.slideRight:
                return SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.18, 0),
                    end: Offset.zero,
                  ).animate(curved),
                  child: child,
                );
            }
          },
        );
}

/// Dialog pop-up dengan efek zoom-in elastis + fade
Future<T?> showVisuraDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color barrierColor = const Color(0x8A000000),
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: barrierColor,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, animation, secondaryAnimation) => builder(ctx),
    transitionBuilder: (ctx, animation, secondaryAnimation, child) {
      final scaleCurve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(scaleCurve),
          child: child,
        ),
      );
    },
  );
}

/// Efek micro-interaction ringan saat tombol/kartu disentuh
class VisuraPressScale extends StatefulWidget {
  final Widget child;
  final double pressedScale;
  final Duration duration;

  const VisuraPressScale({
    super.key,
    required this.child,
    this.pressedScale = 0.96,
    this.duration = const Duration(milliseconds: 90),
  });

  @override
  State<VisuraPressScale> createState() => _VisuraPressScaleState();
}

class _VisuraPressScaleState extends State<VisuraPressScale> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (!_isPressed) setState(() => _isPressed = true);
      },
      onPointerUp: (_) {
        if (_isPressed) setState(() => _isPressed = false);
      },
      onPointerCancel: (_) {
        if (_isPressed) setState(() => _isPressed = false);
      },
      child: AnimatedScale(
        scale: _isPressed ? widget.pressedScale : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Animasi kemunculan bertahap yang ringan
class VisuraEntrance extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final Duration duration;
  final Offset beginOffset;

  const VisuraEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 260),
    this.beginOffset = const Offset(0, 0.06),
  });

  @override
  State<VisuraEntrance> createState() => _VisuraEntranceState();
}

class _VisuraEntranceState extends State<VisuraEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _opacity = Tween<double>(begin: 0.0, end: 1.0).animate(curved);
    _slide = Tween<Offset>(
      begin: widget.beginOffset,
      end: Offset.zero,
    ).animate(curved);

    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _delayTimer = Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

/// Animasi angka bergulir vertikal saat nilai berubah
class VisuraAnimatedCounter extends StatelessWidget {
  final String value;
  final TextStyle? style;
  final Duration duration;

  const VisuraAnimatedCounter({
    super.key,
    required this.value,
    this.style,
    this.duration = const Duration(milliseconds: 260),
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: duration,
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          alignment: Alignment.centerLeft,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.35),
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        ));
        return ClipRect(
          child: SlideTransition(
            position: slide,
            child: FadeTransition(opacity: animation, child: child),
          ),
        );
      },
      child: Text(
        value,
        key: ValueKey(value),
        style: style,
      ),
    );
  }
}

/// Efek getar horizontal saat input login/password salah
class VisuraShake extends StatefulWidget {
  final Widget child;
  final int shakeCount;
  final double distance;

  const VisuraShake({
    super.key,
    required this.child,
    required this.shakeCount,
    this.distance = 10.0,
  });

  @override
  State<VisuraShake> createState() => _VisuraShakeState();
}

class _VisuraShakeState extends State<VisuraShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
  }

  @override
  void didUpdateWidget(covariant VisuraShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shakeCount != oldWidget.shakeCount && widget.shakeCount > 0) {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final dx = math.sin(t * math.pi * 4) * (1 - t) * widget.distance;
        return Transform.translate(
          offset: Offset(dx, 0),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Efek denyut halus
class VisuraPulse extends StatefulWidget {
  final Widget child;
  final double minScale;
  final double maxScale;
  final Duration duration;

  const VisuraPulse({
    super.key,
    required this.child,
    this.minScale = 0.94,
    this.maxScale = 1.06,
    this.duration = const Duration(milliseconds: 1200),
  });

  @override
  State<VisuraPulse> createState() => _VisuraPulseState();
}

class _VisuraPulseState extends State<VisuraPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..repeat(reverse: true);
    _scale = Tween<double>(
      begin: widget.minScale,
      end: widget.maxScale,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(scale: _scale, child: widget.child);
  }
}

/// Perpindahan halaman tab meluncur Kiri/Kanan murni GPU (tanpa Opacity full-screen)
class VisuraDirectionalSwitcher extends StatefulWidget {
  final int currentIndex;
  final List<Widget> children;

  const VisuraDirectionalSwitcher({
    super.key,
    required this.currentIndex,
    required this.children,
  });

  @override
  State<VisuraDirectionalSwitcher> createState() =>
      _VisuraDirectionalSwitcherState();
}

class _VisuraDirectionalSwitcherState extends State<VisuraDirectionalSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late int _activeIndex;
  late int _previousIndex;
  double _direction = 1.0;

  @override
  void initState() {
    super.initState();
    _activeIndex = widget.currentIndex;
    _previousIndex = widget.currentIndex;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: 1.0,
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _previousIndex = _activeIndex;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant VisuraDirectionalSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != _activeIndex) {
      _direction = widget.currentIndex > _activeIndex ? 1.0 : -1.0;
      _previousIndex = _activeIndex;
      _activeIndex = widget.currentIndex;
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

@override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: List.generate(widget.children.length, (index) {
          final isIncoming = index == _activeIndex;
          final isOutgoing =
              _previousIndex != _activeIndex && index == _previousIndex;
          final isVisible = isIncoming || isOutgoing;

          return Offstage(
            offstage: !isVisible,
            child: IgnorePointer(
              ignoring: !isIncoming,
              child: AnimatedBuilder(
                animation: _controller,
                child: RepaintBoundary(child: widget.children[index]),
                builder: (context, cachedChild) {
                  final t = Curves.easeOutQuart.transform(_controller.value);
                  double dx = 0.0;
                  if (isIncoming && _previousIndex != _activeIndex) {
                    dx = _direction * (1.0 - t);
                  } else if (isOutgoing) {
                    dx = -_direction * t;
                  }
                  return FractionalTranslation(
                    translation: Offset(dx, 0),
                    child: cachedChild,
                  );
                },
              ),
            ),
          );
        }),
      ),
    );
  }
}

class VisuraNavItemData {
  final IconData icon;
  final String label;

  const VisuraNavItemData({required this.icon, required this.label});
}

/// Bottom Navigation Bar dengan kapsul aktif yang meluncur cepat mengikuti tab yang diklik
class VisuraSlidingNavBar extends StatelessWidget {
  final int currentIndex;
  final List<VisuraNavItemData> items;
  final ValueChanged<int> onTap;

  const VisuraSlidingNavBar({
    super.key,
    required this.currentIndex,
    required this.items,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 12,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        child: SizedBox(
          height: 66,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / items.length;
              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    left: (currentIndex * itemWidth) + 10,
                    top: 7,
                    bottom: 7,
                    width: itemWidth - 20,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF145E53).withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutBack,
                    left: (currentIndex * itemWidth) + (itemWidth * 0.30),
                    top: 0,
                    width: itemWidth * 0.40,
                    height: 3,
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Color(0xFF145E53),
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: List.generate(items.length, (index) {
                      final item = items[index];
                      final isSelected = currentIndex == index;
                      final color = isSelected
                          ? const Color(0xFF145E53)
                          : const Color(0xFF9E9E9E);

                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onTap(index),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedScale(
                                scale: isSelected ? 1.14 : 1.0,
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOutBack,
                                child: Icon(item.icon, color: color, size: 24),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                item.label,
                                style: TextStyle(
                                  color: color,
                                  fontSize: 11,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Kartu statistik interaktif ringan: dorongan ikut titik sentuh + ripple warna + pop ikon
class VisuraInteractiveStatCard extends StatefulWidget {
  final String value;
  final String title;
  final IconData icon;
  final Color circleColor;
  final VoidCallback? onTap;

  const VisuraInteractiveStatCard({
    super.key,
    required this.value,
    required this.title,
    required this.icon,
    required this.circleColor,
    this.onTap,
  });

  @override
  State<VisuraInteractiveStatCard> createState() =>
      _VisuraInteractiveStatCardState();
}

class _VisuraInteractiveStatCardState extends State<VisuraInteractiveStatCard> {
  bool _isPressed = false;
  Offset _nudge = Offset.zero;

  void _handleDown(Offset localPos, Size size) {
    if (size.width == 0 || size.height == 0) return;
    final dx = ((localPos.dx / size.width) - 0.5) * 0.04;
    final dy = ((localPos.dy / size.height) - 0.5) * 0.04;
    setState(() {
      _isPressed = true;
      _nudge = Offset(dx, dy);
    });
  }

  void _reset() {
    if (_isPressed || _nudge != Offset.zero) {
      setState(() {
        _isPressed = false;
        _nudge = Offset.zero;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardSize = Size(constraints.maxWidth, constraints.maxHeight);
          return AnimatedSlide(
            offset: _nudge,
            duration: Duration(milliseconds: _isPressed ? 80 : 200),
            curve: _isPressed ? Curves.easeOut : Curves.easeOutBack,
            child: AnimatedScale(
              scale: _isPressed ? 0.95 : 1.0,
              duration: Duration(milliseconds: _isPressed ? 80 : 200),
              curve: _isPressed ? Curves.easeOut : Curves.easeOutBack,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x10000000),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    splashColor: widget.circleColor.withValues(alpha: 0.16),
                    highlightColor: widget.circleColor.withValues(alpha: 0.06),
                    onTapDown: (d) => _handleDown(d.localPosition, cardSize),
                    onTapUp: (_) => _reset(),
                    onTapCancel: _reset,
                    onTap: () {
                      _reset();
                      widget.onTap?.call();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              AnimatedScale(
                                scale: _isPressed ? 1.12 : 1.0,
                                duration: const Duration(milliseconds: 160),
                                curve: Curves.easeOutBack,
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: widget.circleColor,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Icon(
                                      widget.icon,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: VisuraAnimatedCounter(
                                  value: widget.value,
                                  style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.black,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF2B2B2B),
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Tombol ikon yang berputar 180° saat diklik
class VisuraSpinIconButton extends StatefulWidget {
  final IconData icon;
  final Color color;
  final double size;
  final String? tooltip;
  final VoidCallback onPressed;

  const VisuraSpinIconButton({
    super.key,
    required this.icon,
    required this.color,
    this.size = 28,
    this.tooltip,
    required this.onPressed,
  });

  @override
  State<VisuraSpinIconButton> createState() => _VisuraSpinIconButtonState();
}

class _VisuraSpinIconButtonState extends State<VisuraSpinIconButton> {
  double _turns = 0.0;

  Future<void> _handleTap() async {
    setState(() => _turns += 0.5);
    await Future.delayed(const Duration(milliseconds: 180));
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      tooltip: widget.tooltip,
      onPressed: _handleTap,
      icon: AnimatedRotation(
        turns: _turns,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        child: Icon(widget.icon, color: widget.color, size: widget.size),
      ),
    );
  }
}

/// Wadah highlight saat kartu Pengunjung diklik
class VisuraHighlightContainer extends StatefulWidget {
  final Widget child;
  final int highlightTrigger;
  final Color highlightColor;
  final BorderRadius borderRadius;

  const VisuraHighlightContainer({
    super.key,
    required this.child,
    required this.highlightTrigger,
    this.highlightColor = const Color(0xFF145E53),
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
  });

  @override
  State<VisuraHighlightContainer> createState() =>
      _VisuraHighlightContainerState();
}

class _VisuraHighlightContainerState extends State<VisuraHighlightContainer> {
  bool _isGlowing = false;
  Timer? _timer;

  @override
  void didUpdateWidget(covariant VisuraHighlightContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.highlightTrigger != oldWidget.highlightTrigger &&
        widget.highlightTrigger > 0) {
      _timer?.cancel();
      setState(() => _isGlowing = true);
      _timer = Timer(const Duration(milliseconds: 600), () {
        if (mounted) setState(() => _isGlowing = false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: widget.borderRadius,
        border: Border.all(
          color: _isGlowing ? widget.highlightColor : Colors.transparent,
          width: 2,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: widget.child,
    );
  }
}