import 'dart:convert';

import 'package:flutter/widgets.dart';

class AdminSearchEntry {
  AdminSearchEntry({
    required this.section,
    required this.title,
    required this.subtitle,
    Iterable<Object?> searchableValues = const [],
  }) : searchText = [
         section,
         title,
         subtitle,
         ...searchableValues.map((value) => value?.toString() ?? ''),
       ].join(' ').toLowerCase();

  factory AdminSearchEntry.fromMap({
    required String section,
    required Map<String, dynamic> data,
    List<String> titleFields = const [
      'name',
      'title',
      'full_name',
      'business_name',
      'action',
      'event',
      'id',
    ],
    List<String> subtitleFields = const [
      'status',
      'email',
      'category',
      'created_at',
    ],
  }) {
    String firstValue(List<String> fields) {
      for (final field in fields) {
        final value = data[field];
        if (value != null && value.toString().trim().isNotEmpty) {
          return value.toString();
        }
      }
      return '';
    }

    return AdminSearchEntry(
      section: section,
      title: firstValue(titleFields),
      subtitle: firstValue(subtitleFields),
      searchableValues: [jsonEncode(data)],
    );
  }

  final String section;
  final String title;
  final String subtitle;
  final String searchText;
}

class AdminSearchIndex extends ChangeNotifier {
  final Map<String, List<AdminSearchEntry>> _entriesBySection = {};

  void updateSection(String section, Iterable<AdminSearchEntry> entries) {
    final nextEntries = List<AdminSearchEntry>.unmodifiable(entries);
    final currentEntries = _entriesBySection[section];
    if (currentEntries != null && currentEntries.length == nextEntries.length) {
      var unchanged = true;
      for (var index = 0; index < currentEntries.length; index++) {
        final current = currentEntries[index];
        final next = nextEntries[index];
        if (current.title != next.title ||
            current.subtitle != next.subtitle ||
            current.searchText != next.searchText) {
          unchanged = false;
          break;
        }
      }
      if (unchanged) return;
    }
    _entriesBySection[section] = nextEntries;
    notifyListeners();
  }

  List<AdminSearchEntry> search(String query) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return const [];
    return [
      for (final sectionEntries in _entriesBySection.values)
        for (final entry in sectionEntries)
          if (entry.searchText.contains(normalizedQuery)) entry,
    ];
  }
}

class AdminSearchIndexScope extends InheritedWidget {
  const AdminSearchIndexScope({
    super.key,
    required this.index,
    required super.child,
  });

  final AdminSearchIndex index;

  static void update(
    BuildContext context,
    String section,
    Iterable<AdminSearchEntry> entries,
  ) {
    final index = context
        .getInheritedWidgetOfExactType<AdminSearchIndexScope>()
        ?.index;
    if (index == null) return;
    final snapshot = List<AdminSearchEntry>.unmodifiable(entries);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) index.updateSection(section, snapshot);
    });
  }

  @override
  bool updateShouldNotify(AdminSearchIndexScope oldWidget) =>
      index != oldWidget.index;
}

class AdminSearchHistory {
  static const maxEntries = 5;

  final List<String> _entries = [];

  List<String> get entries => List.unmodifiable(_entries);

  void add(String query) {
    final normalizedQuery = query.trim();
    if (normalizedQuery.isEmpty) return;
    _entries.removeWhere(
      (entry) => entry.toLowerCase() == normalizedQuery.toLowerCase(),
    );
    _entries.insert(0, normalizedQuery);
    if (_entries.length > maxEntries) {
      _entries.removeRange(maxEntries, _entries.length);
    }
  }

  void remove(String query) {
    _entries.removeWhere((entry) => entry == query);
  }
}
