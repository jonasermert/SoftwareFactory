// Run explicitly with flutter test --platform chrome test/platform/browser_contracts.dart.
// The native suite still discovers each component file separately.
import 'package:flutter_test/flutter_test.dart';

import '../quality/acceptance_panel_test.dart' as acceptancePanel;
import '../projects/account_test.dart' as account;
import '../automation/activity_test.dart' as activity;
import '../quality/analytics_test.dart' as analytics;
import '../board/approvals_test.dart' as approvals;
import '../automation/automation_test.dart' as automation;
import '../setup/security_center_test.dart' as securityCenter;
import '../setup/backup_panel_test.dart' as backupPanel;
import '../board/board_test.dart' as board;
import '../board/board_views_test.dart' as boardViews;
import '../quality/checks_test.dart' as checks;
import '../quality/history_test.dart' as history;
import '../board/issue_links_test.dart' as issueLinks;
import '../projects/project_terminal_test.dart' as projectTerminal;
import '../knowledge/knowledge_test.dart' as knowledge;
import '../board/milestones_test.dart' as milestones;
import '../automation/operations_test.dart' as operations;
import '../quality/phase36_test.dart' as phase36;
import '../quality/platform_acceptance_test.dart' as platformAcceptance;
import '../projects/project_overview_test.dart' as projectOverview;
import '../projects/project_picker_test.dart' as projectPicker;
import '../quality/quality_dashboard_test.dart' as qualityDashboard;
import 'release_manager_test.dart' as releaseManager;
import '../automation/service_status_test.dart' as serviceStatus;
import '../setup/setup_check_panel_test.dart' as setupCheckPanel;
import '../board/task_dependencies_test.dart' as taskDependencies;
import '../board/task_navigation_test.dart' as taskNavigation;
import '../board/tasks_test.dart' as tasks;
import '../projects/terminal_scope_test.dart' as terminalScope;
import '../board/work_order_test.dart' as workOrder;

void main() {
  group('acceptance_panel', acceptancePanel.main);
  group('account', account.main);
  group('activity', activity.main);
  group('analytics', analytics.main);
  group('approvals', approvals.main);
  group('automation', automation.main);
  group('security_center', securityCenter.main);
  group('backup_panel', backupPanel.main);
  group('board', board.main);
  group('board_views', boardViews.main);
  group('checks', checks.main);
  group('history', history.main);
  group('issue_links', issueLinks.main);
  group('project_terminal', projectTerminal.main);
  group('knowledge', knowledge.main);
  group('milestones', milestones.main);
  group('operations', operations.main);
  group('phase36', phase36.main);
  group('platform_acceptance', platformAcceptance.main);
  group('project_overview', projectOverview.main);
  group('project_picker', projectPicker.main);
  group('quality_dashboard', qualityDashboard.main);
  group('release_manager', releaseManager.main);
  group('service_status', serviceStatus.main);
  group('setup_check_panel', setupCheckPanel.main);
  group('task_dependencies', taskDependencies.main);
  group('task_navigation', taskNavigation.main);
  group('tasks', tasks.main);
  group('terminal_scope', terminalScope.main);
  group('work_order', workOrder.main);
}
