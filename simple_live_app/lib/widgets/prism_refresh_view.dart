import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// Pull-to-refresh wrapper over `prism_ui`'s [RefreshScrollView].
///
/// Accepts either a scrollable [child] (such as a [ListView]) or raw [slivers]
/// and manages an internal [ScrollController] when none is supplied.
class PrismRefreshView extends StatefulWidget {
  const PrismRefreshView({
    super.key,
    required this.onRefresh,
    this.controller,
    this.padding = EdgeInsets.zero,
    this.child,
    this.slivers,
  }) : assert(child != null || slivers != null, 'Provide child or slivers.');

  final Future<void> Function() onRefresh;
  final ScrollController? controller;
  final EdgeInsets padding;
  final Widget? child;
  final List<Widget>? slivers;

  @override
  State<PrismRefreshView> createState() => _PrismRefreshViewState();
}

class _PrismRefreshViewState extends State<PrismRefreshView> {
  ScrollController? _ownedController;

  ScrollController get _effectiveController => widget.controller ?? (_ownedController ??= ScrollController());

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    if (child is ListView) {
      return _wrapWithSlivers([
        SliverPadding(
          padding: child.padding ?? EdgeInsets.zero,
          sliver: SliverList(delegate: child.childrenDelegate),
        ),
      ]);
    }
    if (widget.slivers != null) {
      return _wrapWithSlivers(widget.slivers!);
    }
    return _wrapWithSlivers([
      SliverFillRemaining(child: child!),
    ]);
  }

  Widget _wrapWithSlivers(List<Widget> slivers) {
    final sliver = slivers.length == 1 ? slivers.first : SliverMainAxisGroup(slivers: slivers);
    return RefreshScrollView(
      controller: _effectiveController,
      padding: widget.padding,
      semanticChildCount: slivers.length,
      onRefresh: widget.onRefresh,
      sliver: sliver,
    );
  }
}
