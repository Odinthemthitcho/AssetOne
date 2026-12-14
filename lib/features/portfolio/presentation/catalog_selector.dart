import 'package:flutter/material.dart';

/// Search first, explicit manual fallback when the reference catalog is incomplete.
class CatalogSelector extends StatelessWidget {
  const CatalogSelector({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.required = false,
    this.allowCustom = true,
  });
  final String label;
  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final bool required;
  final bool allowCustom;
  @override
  Widget build(BuildContext context) => FormField<String>(
    validator: (_) =>
        required && value.trim().isEmpty ? 'Vui lòng chọn $label' : null,
    builder: (field) => InputDecorator(
      decoration: InputDecoration(labelText: label, errorText: field.errorText),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(value.isEmpty ? 'Chọn $label' : value),
        trailing: const Icon(Icons.search),
        onTap: () async {
          final result = await showDialog<String>(
            context: context,
            builder: (_) => _CatalogDialog(
              label: label,
              options: options,
              allowCustom: allowCustom,
              allowClear: !required,
            ),
          );
          if (!context.mounted || result == null) return;
          onChanged(result);
          field.didChange(result);
        },
      ),
    ),
  );
}

class _CatalogDialog extends StatefulWidget {
  const _CatalogDialog({
    required this.label,
    required this.options,
    required this.allowCustom,
    required this.allowClear,
  });
  final String label;
  final List<String> options;
  final bool allowCustom;
  final bool allowClear;
  @override
  State<_CatalogDialog> createState() => _CatalogDialogState();
}

class _CatalogDialogState extends State<_CatalogDialog> {
  String query = '';
  bool custom = false;
  final controller = TextEditingController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.options
        .toSet()
        .where((v) => v.toLowerCase().contains(query.trim().toLowerCase()))
        .toList();
    return AlertDialog(
      title: Text('Chọn ${widget.label}'),
      content: SizedBox(
        width: 420,
        height: 360,
        child: Column(
          children: [
            TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: custom ? 'Nhập thông tin riêng' : 'Tìm kiếm',
                prefixIcon: Icon(custom ? Icons.edit : Icons.search),
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            if (!custom) ...[
              const SizedBox(height: 8),
              const Text(
                'Danh mục tham khảo / tùy chọn, không xác minh sở hữu.',
              ),
              Expanded(
                child: visible.isEmpty
                    ? const Center(child: Text('Không tìm thấy kết quả.'))
                    : ListView.builder(
                        itemCount: visible.length,
                        itemBuilder: (_, i) => ListTile(
                          title: Text(visible[i]),
                          onTap: () => Navigator.pop(context, visible[i]),
                        ),
                      ),
              ),
              if (widget.allowCustom)
                TextButton.icon(
                  onPressed: () => setState(() {
                    custom = true;
                    controller.clear();
                    query = '';
                  }),
                  icon: const Icon(Icons.edit),
                  label: const Text('Không có trong danh mục – nhập riêng'),
                ),
            ] else ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: query.trim().isEmpty
                    ? null
                    : () => Navigator.pop(context, query.trim()),
                child: const Text('Dùng thông tin này'),
              ),
              TextButton(
                onPressed: () => setState(() {
                  custom = false;
                  controller.clear();
                  query = '';
                }),
                child: const Text('Quay lại danh mục'),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (widget.allowClear)
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Bỏ chọn'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
      ],
    );
  }
}
