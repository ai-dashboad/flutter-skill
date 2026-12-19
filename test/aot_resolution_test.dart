import 'dart:io';

import 'package:flutter_skill/src/cli/launch.dart';
import 'package:flutter_skill/src/cli/setup_priority.dart';
import 'package:flutter_skill/src/cli/tool_priority_prompt.dart';
import 'package:flutter_skill/src/drivers/native_driver.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('setup_priority AOT fallback', () {
    test(
        'embedded toolPriorityPromptContent matches docs/prompts/tool-priority.md',
        () {
      final diskContent =
          File('docs/prompts/tool-priority.md').readAsStringSync();
      expect(toolPriorityPromptContent, equals(diskContent));
    });

    test('falls back to embedded prompt when script is a standalone AOT binary',
        () {
      final content = resolveToolPriorityPromptContent(
        scriptUri: Uri.file('/tmp/nonexistent/bundle/bin/flutter_skill'),
      );
      expect(content, equals(toolPriorityPromptContent));
    });

    test('falls back to embedded prompt when script URI is not a file URI', () {
      final content = resolveToolPriorityPromptContent(
        scriptUri: Uri.parse('data:application/dart;charset=utf-8,main(){}'),
      );
      expect(content, equals(toolPriorityPromptContent));
    });
  });

  group('buildDetachedServerCommand', () {
    test('invokes AOT binary directly without script path', () {
      final cmd = buildDetachedServerCommand(
        id: 'app1',
        uri: 'ws://127.0.0.1:50000/ws',
        projectPath: '/work/app',
        resolvedExecutable: '/opt/dart/install/bundle/bin/flutter_skill',
        executable: 'flutter_skill',
        scriptUri: Uri.file('/opt/dart/install/bundle/bin/flutter_skill'),
      );

      expect(
          cmd.executable, equals('/opt/dart/install/bundle/bin/flutter_skill'));
      expect(
        cmd.args,
        equals([
          'connect',
          '--id=app1',
          '--uri=ws://127.0.0.1:50000/ws',
          '--project=/work/app',
        ]),
      );
    });

    test('invokes dart VM with script path for .dart entrypoints', () {
      final cmd = buildDetachedServerCommand(
        id: 'app1',
        uri: 'ws://127.0.0.1:50000/ws',
        projectPath: '/work/app',
        resolvedExecutable: '/sdk/bin/dart',
        scriptUri: Uri.file('/repo/bin/flutter_skill.dart'),
      );

      expect(cmd.executable, equals('/sdk/bin/dart'));
      expect(
        cmd.args,
        equals([
          '/repo/bin/flutter_skill.dart',
          'connect',
          '--id=app1',
          '--uri=ws://127.0.0.1:50000/ws',
          '--project=/work/app',
        ]),
      );
    });

    test('invokes dart VM with snapshot path for global pub snapshots', () {
      final cmd = buildDetachedServerCommand(
        id: 'app1',
        uri: 'ws://127.0.0.1:50000/ws',
        projectPath: '/work/app',
        resolvedExecutable: '/sdk/bin/dart',
        scriptUri: Uri.file(
          '/home/user/.pub-cache/global_packages/flutter_skill/bin/flutter_skill.dart-3.10.0.snapshot',
        ),
      );

      expect(cmd.executable, equals('/sdk/bin/dart'));
      expect(
        cmd.args,
        equals([
          '/home/user/.pub-cache/global_packages/flutter_skill/bin/flutter_skill.dart-3.10.0.snapshot',
          'connect',
          '--id=app1',
          '--uri=ws://127.0.0.1:50000/ws',
          '--project=/work/app',
        ]),
      );
    });

    test('handles non-file script URI without throwing', () {
      final cmd = buildDetachedServerCommand(
        id: 'app1',
        uri: 'ws://127.0.0.1:50000/ws',
        projectPath: '/work/app',
        resolvedExecutable: '/sdk/bin/dart',
        scriptUri: Uri.parse('data:application/dart;charset=utf-8,main(){}'),
      );

      expect(cmd.executable, equals('/sdk/bin/dart'));
      expect(
        cmd.args,
        equals([
          'run',
          'bin/flutter_skill.dart',
          'connect',
          '--id=app1',
          '--uri=ws://127.0.0.1:50000/ws',
          '--project=/work/app',
        ]),
      );
    });
  });

  group('iosBridgeCandidatePaths', () {
    test(
        'includes resolved binary dir, symlink dir, script source tree, and Homebrew paths',
        () {
      final paths = iosBridgeCandidatePaths(
        resolvedExecutable: '/state/Dart/install/bundle/bin/flutter_skill',
        executable: '/state/Dart/install/bin/flutter_skill',
        scriptUri: Uri.file('/repo/bin/flutter_skill.dart'),
      );

      expect(
        paths,
        containsAllInOrder([
          p.join('/state/Dart/install/bundle/bin', 'fs-ios-bridge'),
          p.join('/state/Dart/install/bundle', 'native', 'ios-hid',
              'fs-ios-bridge'),
          p.join('/state/Dart/install/bin', 'fs-ios-bridge'),
          p.join('/repo', 'native', 'ios-hid', 'fs-ios-bridge'),
          '/opt/homebrew/bin/fs-ios-bridge',
          '/usr/local/bin/fs-ios-bridge',
        ]),
      );
    });

    test('handles non-file script URI without throwing', () {
      final paths = iosBridgeCandidatePaths(
        resolvedExecutable: '/opt/bin/flutter_skill',
        executable: 'flutter_skill',
        scriptUri: Uri.parse('data:application/dart;charset=utf-8,main(){}'),
      );

      expect(paths, contains(p.join('/opt/bin', 'fs-ios-bridge')));
      expect(paths, contains('/opt/homebrew/bin/fs-ios-bridge'));
      expect(paths, contains('/usr/local/bin/fs-ios-bridge'));
    });
  });
}
