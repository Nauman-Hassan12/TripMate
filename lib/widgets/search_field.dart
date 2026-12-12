import 'dart:async';

import 'package:flutter/material.dart';

/// A rounded search box used on the Expenses, Bookings and Itinerary
/// screens. Results update while typing: [onSearch] runs 250 ms after the
/// last key press (so a fast typist does not start a query per letter), or
/// straight away when the clear button is tapped.
class SearchField extends StatefulWidget {
  /// Owned by the screen, so it can also clear the text.
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onSearch;
  final bool autofocus;

  const SearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onSearch,
    this.autofocus = false,
  });

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  TextEditingController get _text => widget.controller;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _text.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {}); // show or hide the clear button
  }

  @override
  void dispose() {
    _wait?.cancel();
    _text.removeListener(_refresh);
    super.dispose();
  }

  void _changed(String value) {
    _wait?.cancel();
    _wait = Timer(
      const Duration(milliseconds: 250),
      () => widget.onSearch(value),
    );
  }

  void _clear() {
    _wait?.cancel();
    _text.clear();
    widget.onSearch('');
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    autofocus: widget.autofocus,
    onChanged: _changed,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: widget.hint,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: _text.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.clear),
              onPressed: _clear,
            ),
      filled: true,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

/// A row of removable chips for the filters in use, with "Clear filters".
class ActiveFilters extends StatelessWidget {
  /// Label and remove action for each active filter.
  final List<(String, VoidCallback)> filters;
  final VoidCallback onClearAll;

  const ActiveFilters({
    super.key,
    required this.filters,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    if (filters.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final (label, remove) in filters)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InputChip(
                label: Text(label),
                onDeleted: remove,
                deleteButtonTooltipMessage: 'Remove filter',
                visualDensity: VisualDensity.compact,
              ),
            ),
          TextButton(onPressed: onClearAll, child: const Text('Clear filters')),
        ],
      ),
    );
  }
}

/// "No matching expenses found." with a button to clear the search.
class NoMatches extends StatelessWidget {
  final String what;
  final VoidCallback onClear;

  const NoMatches({super.key, required this.what, required this.onClear});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.search_off, size: 40, color: Colors.grey),
        const SizedBox(height: 8),
        Text('No matching $what found.', textAlign: TextAlign.center),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: onClear,
          child: const Text('Clear search and filters'),
        ),
      ],
    ),
  );
}
