import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/i18n/app_localizations.dart';

/// 用于从外部重置 Turnstile 验证（令牌是一次性的，登录失败后必须重新验证）。
class CloudflareTurnstileController {
  _CloudflareTurnstileViewState? _state;

  void reset() => _state?.reset();
}

/// 登录页的 Cloudflare Turnstile（Cloudflare 验证码）组件。
///
/// Turnstile 只能在浏览器环境运行，因此用 WebView 承载官方 widget。
/// [baseUrl] 必须与站点域名一致：Cloudflare 会校验 widget 所在页面的
/// hostname 是否在 Site Key 的允许列表里，本地 HTML 页面必须指定站点域名
/// 作为 baseUrl 才能通过校验。
class CloudflareTurnstileView extends StatefulWidget {
  /// Cloudflare Turnstile Site Key（来自站点配置的 `turnstile_site_id`）。
  final String siteKey;

  /// widget 页面所属的站点域名。
  final String baseUrl;

  /// widget 主题：light / dark / auto。
  final String theme;

  /// 使用 Cloudflare 中国网络脚本（challenges.cloudflare-cn.com）。
  final bool chinaNetwork;

  /// 验证成功，返回一次性 token（直接作为登录接口的 `captcha` 提交）。
  final ValueChanged<String> onToken;

  /// 验证失败 / 出错。
  final ValueChanged<String>? onError;

  /// 令牌过期。
  final VoidCallback? onExpired;

  final CloudflareTurnstileController? controller;

  const CloudflareTurnstileView({
    super.key,
    required this.siteKey,
    required this.baseUrl,
    this.theme = 'auto',
    this.chinaNetwork = false,
    required this.onToken,
    this.onError,
    this.onExpired,
    this.controller,
  });

  @override
  State<CloudflareTurnstileView> createState() =>
      _CloudflareTurnstileViewState();
}

class _CloudflareTurnstileViewState extends State<CloudflareTurnstileView> {
  static const String _channelName = 'TurnstileChannel';

  late final WebViewController _webController;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        _channelName,
        onMessageReceived: _onMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != true) return;
            _fail('${error.errorCode} ${error.description}');
          },
        ),
      );
    _load();
  }

  @override
  void didUpdateWidget(covariant CloudflareTurnstileView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.siteKey != widget.siteKey ||
        oldWidget.baseUrl != widget.baseUrl ||
        oldWidget.theme != widget.theme ||
        oldWidget.chinaNetwork != widget.chinaNetwork) {
      widget.controller?._state = this;
      _load();
    }
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    super.dispose();
  }

  void _load() {
    _loading = true;
    _error = null;
    _webController.loadHtmlString(_buildHtml(), baseUrl: widget.baseUrl);
  }

  /// 重新渲染 widget，清空上一次的令牌。
  void reset() {
    _error = null;
    _webController.runJavaScript('renderTurnstile(true);');
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
    });
    widget.onError?.call(message);
  }

  void _onMessage(JavaScriptMessage message) {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(message.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (data['type']) {
      case 'token':
        final token = data['token']?.toString() ?? '';
        if (token.isEmpty) return;
        if (mounted) setState(() => _error = null);
        widget.onToken(token);
        break;
      case 'error':
        _fail(data['code']?.toString() ?? 'unknown');
        break;
      case 'expired':
        widget.onExpired?.call();
        reset();
        break;
    }
  }

  String _buildHtml() {
    final scriptUrl = widget.chinaNetwork
        ? 'https://challenges.cloudflare-cn.com/turnstile/v0/api.js?render=explicit'
        : 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
    final siteKey = jsonEncode(widget.siteKey);
    final theme = jsonEncode(widget.theme);
    final script = jsonEncode(scriptUrl);

    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
<style>
  html, body { margin: 0; padding: 0; background: transparent; }
  #turnstile-container { display: flex; justify-content: center; min-height: 65px; }
</style>
<script>
  var s = document.createElement('script');
  s.src = $script;
  s.async = true;
  s.defer = true;
  document.head.appendChild(s);
</script>
</head>
<body>
<div id="turnstile-container"></div>
<script>
  var widgetId = null;
  function postMsg(obj) {
    var msg = JSON.stringify(obj);
    if (window.${_channelName}) { window.${_channelName}.postMessage(msg); return; }
    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.${_channelName}) {
      window.webkit.messageHandlers.${_channelName}.postMessage(msg);
    }
  }
  function renderTurnstile(force) {
    if (widgetId !== null && !force) return;
    if (!window.turnstile || !window.turnstile.render) {
      setTimeout(function() { renderTurnstile(force); }, 200);
      return;
    }
    try {
      if (widgetId !== null) { window.turnstile.remove(widgetId); widgetId = null; }
      widgetId = window.turnstile.render('#turnstile-container', {
        sitekey: $siteKey,
        theme: $theme,
        size: 'normal',
        callback: function(token) { postMsg({type: 'token', token: token}); },
        'error-callback': function(code) { postMsg({type: 'error', code: String(code || 'unknown')}); },
        'expired-callback': function() { postMsg({type: 'expired'}); },
        'timeout-callback': function() { postMsg({type: 'error', code: 'timeout'}); }
      });
    } catch (e) {
      postMsg({type: 'error', code: String(e)});
    }
  }
  window.addEventListener('load', function() { renderTurnstile(false); });
  setTimeout(function() { renderTurnstile(false); }, 300);
</script>
</body>
</html>
''';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 80,
      child: Stack(
        alignment: Alignment.center,
        children: [
          WebViewWidget(controller: _webController),
          if (_loading)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          if (_error != null && !_loading)
            Positioned.fill(
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  reset();
                },
                child: Container(
                  color: colors.surface,
                  alignment: Alignment.center,
                  child: Text(
                    l10n.t('Cloudflare 验证加载失败，点击重试'),
                    style: TextStyle(fontSize: 13, color: colors.error),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
