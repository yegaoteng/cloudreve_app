import 'package:flutter/material.dart';

import '../../core/i18n/app_localizations.dart';

/// 新建服务端离线下载任务（对应官方 RemoteDownloadDialog：
/// 一行一个 URL / 磁力链，提交到 POST /workflow/download）。
Future<List<String>?> showRemoteDownloadDialog(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<List<String>>(
    context: context,
    builder: (dialog) {
      final l10n = AppLocalizations.of(dialog);
      return AlertDialog(
        title: Text(l10n.t('新建离线下载')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.t('每行一个下载链接或磁力链，任务由服务端执行'),
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(dialog).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                maxLines: 5,
                minLines: 3,
                decoration: InputDecoration(
                  hintText: 'https://example.com/file.zip\nmagnet:?xt=...',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(l10n.t('取消')),
          ),
          FilledButton(
            onPressed: () {
              final urls = controller.text
                  .split(RegExp(r'[\r\n]+'))
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toList();
              if (urls.isEmpty) return;
              Navigator.of(dialog).pop(urls);
            },
            child: Text(l10n.t('创建')),
          ),
        ],
      );
    },
  ).whenComplete(() => controller.dispose());
}
