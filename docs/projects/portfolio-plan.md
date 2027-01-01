# Portfolio and capacity · Phases 931–940

```sh
dart run packages/factory_cli/bin/factory.dart portfolio-plan docs/portfolio-example.json mobile android
(cd extensions/factory_reports && dart test test/planning/planning_test.dart)
```

The local planner reads a [Trustworthy export](../portfolio-example.json) with project groups, responsibilities, representatives, open review numbers and active orders. The role name serves as a preview. Who can read the file, can choose all roles. In a server integration, the approved project set must come from the session. The input file does not belong in a public view.

All times are minutes from the same planning time. Per platform, in capacity, the earliest start of each runner before distribution of listed work. For current jobs, indicate the remaining duration. Remove already completed prerequisites from after. Cycles and missing or invisible dependencies prevent a calculation.

The planner chooses the earliest possible start. In the case of tie, ongoing tasks have priority, then decide appointment and ID. The simulation can reassign Runner. She does not make reservations. The critical path follows the time-determining dependencies and runner occupations of this plan. Buffers count as workload, negative slack means warpage. The variant simulates an additional immediately available runner on the specified platform.

The role mobile sees in the example three tasks with 30 Minutes of load and two minutes of delay. A second Android runner saves ten minutes. The divided 101 Cents are evenly distributed in front of the roller filter. Restcents go to the projects in alphabetical order. Then the visible portions of 51 and 50 Cent together to regain the original cost.
