import 'dart:io';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:sync/sync.dart';

import '../platform/system_words.dart';
import '../services/services.dart';

/// A git error in plain words.
String describeGitError(Object error) => switch (error) {
  GitAuthFailed() => 'The host refused the token. Check it and its expiry date.',
  GitForbidden() => 'The token doesn’t have access to this repository.',
  GitRepositoryNotFound() => 'No repository at that address (or the token can’t see it).',
  GitOffline() => 'You’re offline.',
  GitUnsupportedServer() => 'That address isn’t a git repository served over HTTPS.',
  GitBranchNotFound(:final branch) => 'The branch “$branch” doesn’t exist.',
  GitRateLimited(:final retryAfter) =>
    'The server is busy. Try again ${retryAfter == null ? 'later' : 'in ${retryAfter.inSeconds} seconds'}.',
  GitNetworkError(:final message) => message,
  GitServerError(:final status) => 'The server answered $status.',
  GitUploadInterrupted(:final cause) => describeGitError(cause),
  GitFileTooBig(:final path, :final size) =>
    '“${path.split('/').last}” is ${byteCount(size)}. GitHub’s limit is 100 MB per file.',
  GitPushRejected(:final reason) => 'The repository refused the upload: $reason',
  GitProtocolError(:final message) => 'The server answered something unexpected: $message',
  GitException() => '$error',
  GitHubRepoRefused(:final reason) => reason,
  GitHubSignInError(problem: SignInProblem.denied) => 'GitHub says Note Duo wasn’t allowed in.',
  GitHubSignInError(problem: SignInProblem.expired) => 'The code expired. Get a new one.',
  GitHubSignInError(problem: SignInProblem.notSetUp) =>
    'Note Duo’s GitHub App isn’t set up for connecting with a code (device flow).',
  GitHubSignInError(:final detail) => detail ?? 'GitHub didn’t connect.',
  FileSystemException(:final message, :final osError) => osError == null ? message : '$message: $osError',
  // The secure storage's: the one channel these screens write through.
  PlatformException() => SystemWords.here.keyStoreFailed,
  _ => describeVaultError(error),
};

/// This device's name in commits and conflict copies ("iPhone", "iPad", "Mac", "Windows PC").
String get defaultDeviceName => switch (defaultTargetPlatform) {
  TargetPlatform.macOS => 'Mac',
  TargetPlatform.windows => 'Windows PC',
  TargetPlatform.linux => 'Linux computer',
  TargetPlatform.android => 'Android ${SystemWords.here.deviceName}',
  _ => SystemWords.here.deviceName,
};

/// GitHub's private address for commits, when the token check gave the login.
String defaultEmail(GitAccount? account) {
  final login = account?.login;
  return login != null && account!.host == 'github.com' ? '$login@users.noreply.github.com' : '';
}

/// "GitHub" for github.com, the host itself for others.
String hostLabel(String host) => switch (host.toLowerCase()) {
  'github.com' => 'GitHub',
  'gitlab.com' => 'GitLab',
  'bitbucket.org' => 'Bitbucket',
  'codeberg.org' => 'Codeberg',
  final other => other,
};

/// Where to create a token on known hosts.
Uri? tokenPage(String host) => switch (host.toLowerCase()) {
  'github.com' => Uri.parse('https://github.com/settings/personal-access-tokens/new'),
  'gitlab.com' => Uri.parse('https://gitlab.com/-/user_settings/personal_access_tokens'),
  'codeberg.org' => Uri.parse('https://codeberg.org/user/settings/applications'),
  'bitbucket.org' => Uri.parse('https://bitbucket.org/account/settings/app-passwords/'),
  _ => null,
};

/// "2.4 MB" (decimal units, as the Finder and Files).
String byteCount(int bytes) {
  if (bytes < 1000) return '$bytes bytes';
  const units = ['KB', 'MB', 'GB'];
  var value = bytes / 1000;
  var unit = 0;
  while (value >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }
  return '${value < 10 ? value.toStringAsFixed(1) : value.round()} ${units[unit]}';
}

/// What a download or an upload is doing, and how far it is (without its [amount]: one short line).
String gitProgressLabel(GitProgress p, {bool amount = true}) {
  final much = amount ? gitProgressAmount(p) : null;
  final what = switch (p.phase) {
    GitPhase.connecting => 'Connecting',
    GitPhase.downloading => 'Downloading',
    GitPhase.indexing => 'Unpacking',
    GitPhase.writingFiles => 'Writing files',
    GitPhase.uploading => 'Uploading',
  };
  return much == null ? '$what…' : '$what $much…';
}

/// "2.0 MB" of a download (nobody says its size), "3.0 MB of 12 MB" of an upload.
String? gitProgressAmount(GitProgress p) => switch (p) {
  GitProgress(phase: GitPhase.downloading, :final completed) when completed > 0 => byteCount(completed),
  GitProgress(phase: GitPhase.uploading, :final completed, :final total?) =>
    '${byteCount(completed)} of ${byteCount(total)}',
  GitProgress(phase: GitPhase.writingFiles, :final completed) => '$completed',
  _ => null,
};
