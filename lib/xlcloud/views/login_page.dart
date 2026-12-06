import 'package:flutter/material.dart';

import '../api_client.dart';

/// 星链云登录 / 注册页。
///
/// 样式先用标准组件保证可编译可用，后续用 prism_ui 精致组件美化。
/// [commConfig] 决定注册时是否需要邀请码 / 邮箱验证码（来自 /guest/comm/config）。
class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.api,
    this.inviteForce = false,
    this.emailVerify = false,
    this.onLoggedIn,
  });

  final PanelApiClient api;
  final bool inviteForce;
  final bool emailVerify;
  final void Function(String authData)? onLoggedIn;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _inviteController = TextEditingController();
  final _emailCodeController = TextEditingController();

  bool _isRegister = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _inviteController.dispose();
    _emailCodeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.length < 8) {
      setState(() => _error = '请输入邮箱和至少 8 位的密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final authData = _isRegister
          ? await widget.api.register(
              email: email,
              password: password,
              inviteCode: _inviteController.text.trim(),
              emailCode: _emailCodeController.text.trim(),
            )
          : await widget.api.login(email: email, password: password);
      widget.onLoggedIn?.call(authData);
    } catch (error) {
      setState(() => _error = '操作失败，请检查账号或网络后重试');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _sendEmailCode() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _error = '请先输入邮箱');
      return;
    }
    try {
      await widget.api.sendEmailVerify(email: email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('验证码已发送')),
        );
      }
    } catch (_) {
      setState(() => _error = '验证码发送失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '星链云',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: '邮箱',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: '密码（至少 8 位）',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_isRegister && widget.emailVerify) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _emailCodeController,
                            decoration: const InputDecoration(
                              labelText: '邮箱验证码',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton(
                          onPressed: _busy ? null : _sendEmailCode,
                          child: const Text('获取'),
                        ),
                      ],
                    ),
                  ],
                  // 邀请码仅在面板开启强制邀请(is_invite_force)时显示；
                  // 面板关闭邀请功能时，客户端这里也不显示。
                  if (_isRegister && widget.inviteForce) ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: _inviteController,
                      decoration: const InputDecoration(
                        labelText: '邀请码（必填）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_isRegister ? '注册' : '登录'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _isRegister = !_isRegister;
                            _error = null;
                          }),
                    child: Text(_isRegister ? '已有账号？去登录' : '没有账号？去注册'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
