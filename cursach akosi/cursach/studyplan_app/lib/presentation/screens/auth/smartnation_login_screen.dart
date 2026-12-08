import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../bloc/auth/auth_bloc.dart';
import '../../../bloc/auth/auth_event.dart';
import '../../../bloc/auth/auth_state.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/constants/app_colors.dart';

/// Первый экран: вход через колледжский портал SmartNation.
/// После входа приложение само определяет группу и загружает расписание, задания и оценки.
class SmartNationLoginScreen extends StatefulWidget {
  const SmartNationLoginScreen({super.key});

  @override
  State<SmartNationLoginScreen> createState() => _SmartNationLoginScreenState();
}

class _SmartNationLoginScreenState extends State<SmartNationLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _loginController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _loginController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    context.read<AuthBloc>().add(SmartNationLoginEvent(
          login: _loginController.text.trim(),
          password: _passwordController.text,
        ));
  }

  void _showServerDialog() {
    final controller = TextEditingController(text: ApiConstants.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Адрес сервера'),
        content: TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: 'URL сервера')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                ApiConstants.baseUrl = controller.text.trim();
              }
              Navigator.pop(ctx);
              setState(() {});
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state.errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(state.errorMessage!),
                backgroundColor: AppColors.priorityHigh),
          );
        }
      },
      builder: (context, state) {
        final loading = state.status == AuthStatus.loading;
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 72,
                            height: 72,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: const Icon(Icons.school_rounded,
                                size: 40, color: AppColors.primary),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'Вход через SmartNation',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Используйте логин (ИИН) и пароль колледжского портала. '
                          'Мы автоматически загрузим расписание вашей группы, задания и оценки.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: AppColors.textSecondaryLight,
                              fontSize: 13.5),
                        ),
                        const SizedBox(height: 28),
                        TextFormField(
                          controller: _loginController,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          enabled: !loading,
                          decoration: const InputDecoration(
                            labelText: 'ИИН или логин',
                            prefixIcon: Icon(Icons.badge_outlined),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Введите ИИН или логин'
                              : null,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscure,
                          enabled: !loading,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Пароль',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(_obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined),
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                            ),
                          ),
                          validator: (v) => (v == null || v.isEmpty)
                              ? 'Введите пароль'
                              : null,
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: loading ? null : _submit,
                            child: loading
                                ? const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white),
                                      ),
                                      SizedBox(width: 12),
                                      Text('Подключаемся к SmartNation…'),
                                    ],
                                  )
                                : const Text('Войти',
                                    style: TextStyle(fontSize: 16)),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Пароль хранится на сервере приложения в зашифрованном виде и нужен только '
                          'для обновления оценок и заданий.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondaryLight),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: loading ? null : _showServerDialog,
                          icon: const Icon(Icons.dns_outlined, size: 16),
                          label: Text('Сервер: ${ApiConstants.baseUrl}',
                              style: const TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
