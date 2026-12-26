// Run explicitly with flutter test --platform chrome test/browser_contracts.dart.
// The native suite still discovers each component file separately.
import 'package:flutter_test/flutter_test.dart';

import 'acceptance_panel_test.dart' as acceptancePanel;
import 'account_test.dart' as account;
import 'activity_test.dart' as activity;
import 'analytics_test.dart' as analytics;
import 'approvals_test.dart' as approvals;
import 'automation_test.dart' as automation;
import 'security_center_test.dart' as securityCenter;
import 'backup_panel_test.dart' as backupPanel;
import 'board_test.dart' as board;
import 'board_views_test.dart' as boardViews;
import 'checks_test.dart' as checks;
import 'history_test.dart' as history;
import 'issue_links_test.dart' as issueLinks;
import 'project_terminal_test.dart' as projectTerminal;
import 'knowledge_test.dart' as knowledge;
import 'milestones_test.dart' as milestones;
import 'operations_test.dart' as operations;
import 'phase36_test.dart' as phase36;
import 'platform_acceptance_test.dart' as platformAcceptance;
import 'project_overview_test.dart' as projectOverview;
import 'project_picker_test.dart' as projectPicker;
import 'quality_dashboard_test.dart' as qualityDashboard;
import 'release_manager_test.dart' as releaseManager;
import 'service_status_test.dart' as serviceStatus;
import 'setup_check_panel_test.dart' as setupCheckPanel;
import 'task_dependencies_test.dart' as taskDependencies;
import 'task_navigation_test.dart' as taskNavigation;
import 'tasks_test.dart' as tasks;
import 'terminal_scope_test.dart' as terminalScope;
import 'work_order_test.dart' as workOrder;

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
