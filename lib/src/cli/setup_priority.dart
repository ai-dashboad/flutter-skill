import 'dart:io';

import 'package:path/path.dart' as p;

import 'tool_priority_prompt.dart';

/// Resolves the tool-priority prompt content.
///
/// Prefers `docs/prompts/tool-priority.md` relative to the running script when
/// executing from a source checkout, and falls back to the embedded
/// [toolPriorityPromptContent] for standalone AOT binaries (`dart install`,
/// `dart compile exe`) and pub.dev global installations where `docs/` is not
/// packaged alongside the executable.
String resolveToolPriorityPromptContent({Uri? scriptUri}) {
  final uri = scriptUri ?? Platform.script;
  if (uri.scheme == 'file') {
    final scriptPath = uri.toFilePath();
    final projectRoot = p.dirname(p.dirname(scriptPath));
    final sourceFile =
        File(p.join(projectRoot, 'docs', 'prompts', 'tool-priority.md'));
    if (sourceFile.existsSync()) {
      return sourceFile.readAsStringSync();
    }
  }
  return toolPriorityPromptContent;
}

/// Setup tool priority rules for Claude Code
Future<void> runSetupPriority(List<String> args) async {
  final force = args.contains('--force');
  final silent = args.contains('--silent');

  if (!silent) {
    print('🚀 Setting up flutter-skill tool priority rules...\n');
  }

  // Claude Code prompts directory
  final homeDir =
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  if (homeDir == null) {
    stderr.writeln('❌ Error: Could not determine home directory');
    exit(1);
  }

  final claudeDir = Directory(p.join(homeDir, '.claude'));
  final claudePrompts = Directory(p.join(claudeDir.path, 'prompts'));
  final targetFile =
      File(p.join(claudePrompts.path, 'flutter-tool-priority.md'));

  // Check if already installed
  if (targetFile.existsSync() && !force) {
    if (!silent) {
      print('✅ Tool priority rules already installed!');
      print('   Location: ${targetFile.path}');
      print('   Use --force to reinstall\n');
    }
    return;
  }

  // Create directories
  if (!claudePrompts.existsSync()) {
    claudePrompts.createSync(recursive: true);
    if (!silent) {
      print('📁 Created directory: ${claudePrompts.path}');
    }
  }

  // Write rules file
  try {
    final content = resolveToolPriorityPromptContent();
    targetFile.writeAsStringSync(content);
    if (!silent) {
      print('✅ Tool priority rules installed!\n');
      print('Installed to:');
      print('  ${targetFile.path}\n');
      print('📝 What this does:');
      print(
          '  • Claude Code will now ALWAYS prioritize flutter-skill over Dart MCP');
      print('  • Applies to ALL Flutter testing scenarios');
      print('  • No manual tool selection needed\n');
      print('✨ Ready to use!');
      print(
          'Next time you ask Claude to test a Flutter app, it will automatically:');
      print('  1. Use flutter-skill tools');
      print('  2. Add --vm-service-port=50000 flag');
      print('  3. Never suggest Dart MCP for Flutter testing\n');
    }
  } catch (e) {
    stderr.writeln('❌ Error installing rules: $e');
    exit(1);
  }
}

/// Check if tool priority rules are installed
bool isToolPriorityInstalled() {
  final homeDir =
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  if (homeDir == null) return false;

  final targetFile =
      File(p.join(homeDir, '.claude', 'prompts', 'flutter-tool-priority.md'));
  return targetFile.existsSync();
}

/// Show setup reminder if not installed
void showSetupReminder() {
  if (!isToolPriorityInstalled()) {
    print('');
    print(
        '💡 Tip: Install tool priority rules for better Claude Code integration');
    print('   Run: flutter_skill setup');
    print(
        '   This ensures Claude always uses flutter-skill instead of Dart MCP\n');
  }
}
