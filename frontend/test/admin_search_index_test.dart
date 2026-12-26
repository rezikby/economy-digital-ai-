import 'package:aplikasi_economy_digital_ai/presentation/superadmin/models/admin_search_index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'search history keeps five recent unique queries and can remove one',
    () {
      final history = AdminSearchHistory()
        ..add('users')
        ..add('complaints')
        ..add('audit')
        ..add('seller')
        ..add('monitoring')
        ..add('users');

      expect(history.entries, [
        'users',
        'monitoring',
        'seller',
        'audit',
        'complaints',
      ]);

      history.remove('seller');
      expect(history.entries, ['users', 'monitoring', 'audit', 'complaints']);
    },
  );

  test('search index searches data loaded from multiple admin pages', () {
    final index = AdminSearchIndex()
      ..updateSection('Pengguna', [
        AdminSearchEntry(
          section: 'Pengguna',
          title: 'Alya Putri',
          subtitle: 'alya@example.com',
        ),
      ])
      ..updateSection('Komplain', [
        AdminSearchEntry(
          section: 'Komplain',
          title: 'Pesanan terlambat',
          subtitle: 'Tiket NN-204',
          searchableValues: ['Alya Putri', 'OPEN'],
        ),
      ]);
    addTearDown(index.dispose);

    expect(index.search('alya').map((entry) => entry.section), [
      'Pengguna',
      'Komplain',
    ]);
    expect(index.search('nn-204').single.section, 'Komplain');

    index.updateSection('Pengguna', const []);
    expect(index.search('alya').map((entry) => entry.section), ['Komplain']);
  });
}
