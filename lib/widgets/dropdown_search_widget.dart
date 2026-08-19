import 'package:flutter/material.dart';
import 'package:m3u_playlist/widgets/search_widget.dart';

class DropdownSearchWidget extends StatefulWidget {
  final TextEditingController controller;
  final double width;
  final ValueChanged<bool>? onFocusChanged;
  final LayerLink searchLayerLink;

  const DropdownSearchWidget({
    super.key,
    required this.width,
    required this.controller,
    required this.searchLayerLink,
    this.onFocusChanged,
  });

  @override
  State<DropdownSearchWidget> createState() => _DropdownSearchWidget();
}

class _DropdownSearchWidget extends State<DropdownSearchWidget> {
  final FocusNode focus = FocusNode();
  OverlayEntry? _searchOverlay;

  @override
  void initState() {
    super.initState();

    focus.addListener(_focusChanged);
  }

  @override
  void dispose() {
    _hideSearchShortcuts();

    focus.removeListener(_focusChanged);
    focus.dispose();

    super.dispose();
  }

  void _focusChanged() {
    setState(() {});

    widget.onFocusChanged?.call(focus.hasFocus);
  }

  void _showSearchShortcuts() {
    if (_searchOverlay != null) {
      return;
    }

    _searchOverlay = OverlayEntry(
      builder: (context) {
        return CompositedTransformFollower(
          link: widget.searchLayerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 45),
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 220,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _searchShortcut('title:'),
                  _searchShortcut('artist:'),
                  _searchShortcut('album:'),
                ],
              ),
            ),
          ),
        );
      },
    );

    Overlay.of(context).insert(_searchOverlay!);
  }

  void _hideSearchShortcuts() {
    _searchOverlay?.remove();
    _searchOverlay = null;
  }

  Widget searchBar(double searchWidth) {
    return CompositedTransformTarget(
      link: widget.searchLayerLink,
      child: SearchWidget(
        width: searchWidth,
        controller: widget.controller,
        onFocusChanged: (focused) {
          if (focused) {
            _showSearchShortcuts();
          } else {
            Future.delayed(const Duration(milliseconds: 100), () {
              if (mounted) {
                _hideSearchShortcuts();
              }
            });
          }
        },
      ),
    );
  }

  Widget _searchShortcut(String value) {
    return ListTile(
      dense: true,
      title: Text(value),
      onTap: () {
        final controller = widget.controller;
        final selection = controller.selection;

        final start = selection.start < 0
            ? controller.text.length
            : selection.start;

        final end = selection.end < 0 ? start : selection.end;

        final newText = controller.text.replaceRange(start, end, value);

        controller.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: start + value.length),
        );
        _hideSearchShortcuts();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return searchBar(widget.width);
  }
}
