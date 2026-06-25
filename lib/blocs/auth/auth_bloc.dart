import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

part 'auth_event.dart';
part 'auth_state.dart';

/// Owns authentication: mirrors Supabase's auth state into the UI and handles
/// sign-up / sign-in / sign-out requests.
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final GoTrueClient _auth;
  StreamSubscription<supabase.AuthState>? _authSub;

  AuthBloc(SupabaseClient client)
      : _auth = client.auth,
        super(const AuthState()) {
    on<AuthUserChanged>(_onUserChanged);
    on<AuthSignInRequested>(_onSignIn);
    on<AuthSignUpRequested>(_onSignUp);
    on<AuthSignOutRequested>(_onSignOut);

    // Seed with the current session, then listen for changes.
    add(AuthUserChanged(_auth.currentUser));
    _authSub = _auth.onAuthStateChange.listen((data) {
      add(AuthUserChanged(data.session?.user));
    });
  }

  void _onUserChanged(AuthUserChanged event, Emitter<AuthState> emit) {
    emit(state.copyWith(
      status: event.user != null
          ? AuthStatus.authenticated
          : AuthStatus.unauthenticated,
      user: event.user,
      clearUser: event.user == null,
    ));
  }

  Future<void> _onSignIn(
      AuthSignInRequested event, Emitter<AuthState> emit) async {
    emit(state.copyWith(submitting: true, clearError: true));
    try {
      await _auth.signInWithPassword(
        email: event.email.trim(),
        password: event.password,
      );
      emit(state.copyWith(submitting: false));
    } on AuthException catch (e) {
      emit(state.copyWith(submitting: false, error: e.message));
    } catch (_) {
      emit(state.copyWith(
          submitting: false, error: 'Sign in failed. Please try again.'));
    }
  }

  Future<void> _onSignUp(
      AuthSignUpRequested event, Emitter<AuthState> emit) async {
    emit(state.copyWith(submitting: true, clearError: true));
    try {
      final res = await _auth.signUp(
        email: event.email.trim(),
        password: event.password,
      );
      // If email confirmation is enabled there's no session yet; surface that.
      if (res.session == null && res.user != null) {
        emit(state.copyWith(
          submitting: false,
          error: 'Check your email to confirm your account, then sign in.',
        ));
      } else {
        emit(state.copyWith(submitting: false));
      }
    } on AuthException catch (e) {
      emit(state.copyWith(submitting: false, error: e.message));
    } catch (_) {
      emit(state.copyWith(
          submitting: false, error: 'Sign up failed. Please try again.'));
    }
  }

  Future<void> _onSignOut(
      AuthSignOutRequested event, Emitter<AuthState> emit) async {
    await _auth.signOut();
  }

  @override
  Future<void> close() {
    _authSub?.cancel();
    return super.close();
  }
}
