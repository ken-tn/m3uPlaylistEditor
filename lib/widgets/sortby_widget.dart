import 'package:flutter/material.dart';

class SortByWidget extends StatefulWidget {
  final String dropdownValue;
  final List<String> dropDownList;
  final ChangeCallback onChanged;

  const SortByWidget({
    super.key,
    required this.dropdownValue,
    required this.dropDownList,
    required this.onChanged,
  });

  @override
  State<SortByWidget> createState() => _SortByWidget();
}

class _SortByWidget extends State<SortByWidget> {
  @override
  Widget build(BuildContext context) {
    return DropdownButton(
      value: widget.dropdownValue,
      icon: const Row(
        children: [
          Padding(padding: EdgeInsets.all(3.0)),
          Icon(Icons.sort),
        ],
      ),
      items: widget.dropDownList.map<DropdownMenuItem<String>>((String value) {
        return DropdownMenuItem<String>(value: value, child: Text(value));
      }).toList(),
      onChanged: (String? value) {
        // This is called when the user selects an item.
        widget.onChanged(value!);
      },
    );
  }
}

typedef ChangeCallback = void Function(String value);
