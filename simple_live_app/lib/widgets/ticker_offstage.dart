import 'package:flutter/widgets.dart';

class TickerOffstage extends StatelessWidget {
  const TickerOffstage({
    super.key,
    required this.offstage,
    required this.child,
  });

  final bool offstage;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: offstage,
      child: TickerMode(enabled: !offstage, child: child),
    );
  }
}
