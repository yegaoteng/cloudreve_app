import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_localizations.dart';
import '../core/network/api_exception.dart';
import '../core/network/cloudreve_api.dart';
import '../core/network/fixed_site.dart';
import '../providers/api_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/site_config_provider.dart';
import '../widgets/common/cloudflare_turnstile_view.dart';
import '../widgets/common/site_logo.dart';
import '../widgets/popup/theme_popup.dart';
import '../providers/settings_provider.dart';

/// 登录页（固定站点，支持 Cloudflare Turnstile 验证码）。
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _captchaCtrl = TextEditingController();

  bool _obscure = true;
  bool _submitting = false;
  CaptchaResult? _captcha;
  bool _captchaLoading = false;

  /// Cloudflare Turnstile 令牌是一次性的，登录失败或过期后需重新验证。
  final _turnstileController = CloudflareTurnstileController();
  String? _turnstileToken;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _captchaCtrl.dispose();
    super.dispose();
  }

  /// 当前站点是否要求 Cloudflare Turnstile 人机验证。
  bool _isTurnstile(bool needCaptcha) {
    if (!needCaptcha) return false;
    final loginConfig = ref.read(loginConfigProvider).valueOrNull;
    final config = ref.read(siteConfigProvider).valueOrNull;
    return fixedTurnstileSiteKey.isNotEmpty ||
        (loginConfig?.isTurnstileCaptcha ?? false) ||
        (config?.isTurnstileCaptcha ?? false);
  }

  /// 优先用登录配置里的 Site Key，回退到站点基础配置。
  String _turnstileSiteKey() {
    final loginConfig = ref.read(loginConfigProvider).valueOrNull;
    final config = ref.read(siteConfigProvider).valueOrNull;
    return loginConfig?.turnstileSiteId ??
        config?.turnstileSiteId ??
        fixedTurnstileSiteKey;
  }

  Future<void> _loadCaptcha() async {
    final l10n = AppLocalizations.of(context);
    final api = ref.read(apiProvider);
    setState(() => _captchaLoading = true);
    try {
      final c = await api.getCaptcha();
      if (mounted) setState(() => _captcha = c);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.t('验证码加载失败：{error}', args: {'error': '$e'}),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _captchaLoading = false);
    }
  }

  void _resetTurnstile() {
    if (!mounted) return;
    setState(() => _turnstileToken = null);
    _turnstileController.reset();
  }

  Future<void> _login() async {
    final l10n = AppLocalizations.of(context);
    final needCaptcha =
        ref.read(loginConfigProvider).valueOrNull?.captchaEnabled ?? false;
    final turnstile = _isTurnstile(needCaptcha);
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      _toast(l10n.t('请输入邮箱和密码'));
      return;
    }
    if (needCaptcha && !turnstile && _captchaCtrl.text.trim().isEmpty) {
      _toast(l10n.t('请输入验证码'));
      return;
    }
    if (turnstile && (_turnstileToken?.isEmpty ?? true)) {
      _toast(l10n.t('请先完成 Cloudflare 人机验证'));
      return;
    }

    setState(() => _submitting = true);
    try {
      final api = ref.read(apiProvider);
      final result = await api.login(
        email: email,
        password: password,
        // Cloudreve v4 后端按 captcha_type 取字段：
        // - normal：captcha=用户输入，ticket=/site/captcha 返回的票据；
        // - turnstile / cap：ticket=验证 token（服务端拿它去 siteverify）；
        // - recaptcha：captcha=验证 token。
        // 之前把 Turnstile token 放进 captcha，后端会拿空的 ticket 校验，
        // 于是即使 widget 验证通过也返回 "Captcha validation failed"。
        captcha: turnstile
            ? null
            : (needCaptcha ? _captchaCtrl.text.trim() : null),
        ticket: turnstile
            ? _turnstileToken
            : (needCaptcha ? _captcha?.ticket : null),
      );
      await ref
          .read(authProvider.notifier)
          .signIn(ref.read(currentSiteProvider) ?? fixedSite, result.token, result.user);
    } on ApiException catch (e) {
      if (mounted) {
        if (e.isTwoFactor) {
          _toast(l10n.t('该账号需要两步验证，暂不支持'));
        } else {
          _toast(e.message.isEmpty ? l10n.t('登录失败') : e.message);
        }
        if (turnstile) {
          _resetTurnstile();
        } else if (needCaptcha) {
          _loadCaptcha();
          _captchaCtrl.clear();
        }
      }
    } catch (e) {
      if (mounted) {
        _toast(l10n.t('登录失败：{error}', args: {'error': '$e'}));
        if (turnstile) _resetTurnstile();
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(siteConfigProvider).valueOrNull;
    final loginConfig = ref.watch(loginConfigProvider).valueOrNull;
    final l10n = AppLocalizations.of(context);
    final needCaptcha = loginConfig?.captchaEnabled ?? false;
    final turnstile = _isTurnstile(needCaptcha);
    final siteKey = _turnstileSiteKey();

    if (needCaptcha && !turnstile && _captcha == null && !_captchaLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadCaptcha());
    }

    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(config?.title ?? fixedSite.name),
        actions: const [
          ThemeModeMenu(),
          SizedBox(width: 4),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SiteLogo(
                  height: 72,
                  maxWidth: 240,
                  fallback: Icon(Icons.cloud_outlined,
                      size: 72, color: scheme.primary),
                ),
                const SizedBox(height: 12),
                Text(
                  config?.title ?? fixedSite.name,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: InputDecoration(
                    labelText: l10n.t('邮箱'),
                    prefixIcon: const Icon(Icons.email_outlined),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _passwordCtrl,
                  obscureText: _obscure,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: l10n.t('密码'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                          _obscure ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                if (needCaptcha && !turnstile) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _captchaCtrl,
                          decoration: InputDecoration(
                            labelText: l10n.t('验证码'),
                            prefixIcon: const Icon(Icons.verified_outlined),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _buildCaptchaImage(),
                    ],
                  ),
                ],
                if (turnstile) ...[
                  const SizedBox(height: 16),
                  if (siteKey.isEmpty)
                    _buildTurnstileMissing(l10n)
                  else
                    CloudflareTurnstileView(
                      siteKey: siteKey,
                      baseUrl: ref.read(activeSiteUrlProvider),
                      theme: Theme.of(context).brightness == Brightness.dark
                          ? 'dark'
                          : 'light',
                      chinaNetwork: fixedTurnstileChinaNetwork,
                      controller: _turnstileController,
                      onToken: (token) {
                        if (mounted) setState(() => _turnstileToken = token);
                      },
                      onError: (_) {
                        if (mounted) setState(() => _turnstileToken = null);
                      },
                      onExpired: () {
                        if (mounted) setState(() => _turnstileToken = null);
                      },
                    ),
                  if (_turnstileToken != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_outline,
                              size: 14, color: scheme.primary),
                          const SizedBox(width: 6),
                          Text(
                            l10n.t('Cloudflare 验证已通过'),
                            style: TextStyle(
                                fontSize: 12, color: scheme.primary),
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _submitting ? null : _login,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l10n.t('登录')),
                ),
                const SizedBox(height: 12),
                Text(
                  ref.read(activeSiteUrlProvider),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 站点配置里没有下发 Turnstile Site Key 时给出重试入口。
  Widget _buildTurnstileMissing(AppLocalizations l10n) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.t('未获取到 Cloudflare 验证码配置'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: colors.error),
        ),
        TextButton.icon(
          onPressed: () {
            ref.refresh(siteConfigProvider);
            ref.refresh(loginConfigProvider);
          },
          icon: const Icon(Icons.refresh, size: 16),
          label: Text(l10n.t('重新获取')),
        ),
      ],
    );
  }

  Widget _buildCaptchaImage() {
    final c = _captcha;
    return InkWell(
      onTap: _captchaLoading ? null : _loadCaptcha,
      child: Container(
        width: 120,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(4),
        ),
        child: c == null
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2))
            : _imageFromDataUri(c.image),
      ),
    );
  }

  Widget _imageFromDataUri(String dataUri) {
    final l10n = AppLocalizations.of(context);
    if (!dataUri.startsWith('data:') || !dataUri.contains(',')) {
      return Text(l10n.t('点击刷新'));
    }
    final base64 = dataUri.substring(dataUri.indexOf(',') + 1);
    try {
      final bytes = base64Decode(base64);
      return Image.memory(bytes, fit: BoxFit.cover);
    } catch (_) {
      return Text(l10n.t('点击刷新'));
    }
  }
}
