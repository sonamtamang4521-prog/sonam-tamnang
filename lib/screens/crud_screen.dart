import 'dart:convert';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../database/db_helper.dart';

class CrudScreen extends StatefulWidget {
  const CrudScreen({super.key});

  @override
  State<CrudScreen> createState() => _CrudScreenState();
}

class _CrudScreenState extends State<CrudScreen> {
  // DB helper singleton
  final _db = DatabaseHelper.instance;

  // Holds current list of emails shown in the UI
  final List<Map<String, dynamic>> _emails = [];

  // Form controllers for the Add/Edit dialog
  final _senderCtrl  = TextEditingController();
  final _subjectCtrl = TextEditingController();
  final _previewCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadEmails(); // populate list on screen open
  }

  @override
  void dispose() {
    _senderCtrl.dispose();
    _subjectCtrl.dispose();
    _previewCtrl.dispose();
    super.dispose();
  }

  // ── READ: fetch all rows from SQLite ────────────────────────────────────────
  Future<void> _loadEmails() async {
    final data = await _db.getAllEmails();
    if (!mounted) return;
    setState(() {
      _emails.clear();
      _emails.addAll(data);
    });
  }

  // ── IMPORT from bundled JSON asset ──────────────────────────────────────────
  Future<void> _importFromJson() async {
    try {
      final jsonString = await rootBundle.loadString('assets/emails.json');
      final List<dynamic> jsonList = jsonDecode(jsonString);

      final records = jsonList.map((e) => {
        'sender':  e['sender']  ?? '',
        'subject': e['subject'] ?? '',
        'preview': e['preview'] ?? '',
        'time':    e['time']    ?? '',
        'isRead':  (e['isRead'] == true) ? 1 : 0,
      }).toList();

      await _db.insertAll(records);
      await _loadEmails();
      if (!mounted) return;
      _showSnack('Imported ${records.length} emails from JSON ✓');
    } catch (e) {
      if (!mounted) return;
      _showSnack('Import failed: $e');
    }
  }

  // ── IMPORT from user-selected Excel (.xlsx) file ────────────────────────────
  Future<void> _importFromExcel() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    if (result == null || result.files.single.bytes == null) return;

    final excel = Excel.decodeBytes(result.files.single.bytes!);
    final sheet = excel.tables[excel.tables.keys.first];
    if (sheet == null) return;

    final records = <Map<String, dynamic>>[];

    for (int i = 1; i < sheet.maxRows; i++) {
      final row = sheet.row(i);
      if (row.isEmpty) continue;

      records.add({
        'sender':  row[0]?.value?.toString() ?? '',
        'subject': row[1]?.value?.toString() ?? '',
        'preview': row[2]?.value?.toString() ?? '',
        'time':    row[3]?.value?.toString() ?? '',
        'isRead':  0,
      });
    }

    await _db.insertAll(records);
    await _loadEmails();
    if (!mounted) return;
    _showSnack('Imported ${records.length} emails from Excel ✓');
  }

  // ── CREATE / UPDATE dialog ───────────────────────────────────────────────────
  void _showForm({Map<String, dynamic>? existing}) {
    _senderCtrl.text  = existing?['sender']  ?? '';
    _subjectCtrl.text = existing?['subject'] ?? '';
    _previewCtrl.text = existing?['preview'] ?? '';

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(existing == null ? 'Add Email' : 'Edit Email'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _senderCtrl,  decoration: const InputDecoration(labelText: 'Sender')),
            TextField(controller: _subjectCtrl, decoration: const InputDecoration(labelText: 'Subject')),
            TextField(controller: _previewCtrl, decoration: const InputDecoration(labelText: 'Preview')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final record = {
                'sender':  _senderCtrl.text.trim(),
                'subject': _subjectCtrl.text.trim(),
                'preview': _previewCtrl.text.trim(),
                'time':    DateTime.now().toString().substring(0, 16),
                'isRead':  0,
              };

              if (existing == null) {
                await _db.insertEmail(record);
                if (!mounted) return;
                _showSnack('Email added ✓');
              } else {
                await _db.updateEmail(existing['id'] as int, record);
                if (!mounted) return;
                _showSnack('Email updated ✓');
              }

              Navigator.pop(context);
              _loadEmails();
            },
            child: Text(existing == null ? 'Add' : 'Save'),
          ),
        ],
      ),
    );
  }

  // ── DELETE with confirmation ─────────────────────────────────────────────────
  void _confirmDelete(int id, String sender) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Email'),
        content: Text('Delete email from "$sender"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _db.deleteEmail(id);
              if (!mounted) return;
              Navigator.pop(context);
              _loadEmails();
              _showSnack('Deleted ✓');
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ── Clear all records ────────────────────────────────────────────────────────
  Future<void> _clearAll() async {
    await _db.clearAll();
    await _loadEmails();
    if (!mounted) return;
    _showSnack('All records cleared');
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  // ── BUILD ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SQLite CRUD'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.data_object),
            tooltip: 'Import JSON',
            onPressed: _importFromJson,
          ),
          IconButton(
            icon: const Icon(Icons.table_chart),
            tooltip: 'Import Excel',
            onPressed: _importFromExcel,
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep),
            tooltip: 'Clear All',
            onPressed: _clearAll,
          ),
        ],
      ),
      body: _emails.isEmpty
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inbox, size: 64, color: Colors.grey),
                  SizedBox(height: 8),
                  Text('No emails. Add one or import.', style: TextStyle(color: Colors.grey)),
                ],
              ),
            )
          : ListView.separated(
              itemCount: _emails.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final email = _emails[index];
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.blue.shade700,
                    child: Text(
                      (email['sender'] as String).isNotEmpty
                          ? (email['sender'] as String)[0].toUpperCase()
                          : '?',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text(email['sender'],
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    email['subject'],
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.blue),
                        onPressed: () => _showForm(existing: email),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () => _confirmDelete(
                          email['id'] as int,
                          email['sender'] as String,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showForm(),
        tooltip: 'Add Email',
        child: const Icon(Icons.add),
      ),
    );
  }
}