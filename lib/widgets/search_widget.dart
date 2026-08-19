import 'package:flutter/material.dart';

class SearchWidget extends StatefulWidget {
  final double width;
  final TextEditingController controller;
  final ValueChanged<bool>? onFocusChanged;

  const SearchWidget({
    super.key,
    required this.width,
    required this.controller,
    this.onFocusChanged,
  });

  @override
  State<SearchWidget> createState() => _SearchWidget();
}

class _SearchWidget extends State<SearchWidget> {
  final FocusNode focus = FocusNode();

  @override
  void initState() {
    super.initState();

    focus.addListener(_focusChanged);
  }

  @override
  void dispose() {
    focus.removeListener(_focusChanged);
    focus.dispose();

    super.dispose();
  }

  void _focusChanged() {
    setState(() {});

    widget.onFocusChanged?.call(focus.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return SizedBox(
      width: widget.width,
      child: TextField(
        controller: controller,
        focusNode: focus,
        onTap: () {
          FocusScope.of(context).requestFocus(focus);
        },
        decoration: InputDecoration(
          hintText: focus.hasFocus ? 'Search...' : null,
          border: InputBorder.none,
          prefixIcon: (focus.hasFocus || controller.text.isNotEmpty)
              ? null
              : const Icon(Icons.search),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 5,
            minHeight: 5,
          ),
          suffixIcon: ClipOval(
            child: Material(
              color: Colors.transparent,
              child: (focus.hasFocus || controller.text.isNotEmpty)
                  ? IconButton(
                      onPressed: controller.clear,
                      icon: const Icon(Icons.clear),
                    )
                  : null,
            ),
          ),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 5,
            minHeight: 5,
          ),
        ),
      ),
    );
  }
}
