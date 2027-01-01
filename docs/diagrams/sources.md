# Chart sources

After editing these Mermaid diagrams, run `dart run tools/docs/readme_diagrams.dart` from the repository root with Dart and Graphviz installed. This rebuilds the SVG flowcharts, sequence diagrams and schedules.

## 01 · From issue to release

```mermaid
flowchart TD
    A["Issue in the target project"] --> B{"Objective and mission permitted?"}
    B -->|No| C["Report reason and stop"]
    B -->|Yes| K["Select required roles"]
    K --> D["Specification in draft"]
    D --> E{"Revision approved?"}
    E -->|Revise| D
    E -->|Cancel| C
    E -->|Yes| F["Selecting suitable workers"]
    F -->|Markdown only| W["Documentation and link checking"]
    W --> H{"Independent review"}
    F -->|Code| G["Builders and Tests"]
    G --> Q{"QA verifies evidence"}
    Q -->|Sensitive and passed| S["Defensive safety inspection"]
    S --> H
    Q -->|Passed or blocked| H
    Q -->|Reproducible failure| L{"Diagnosis and residual budget"}
    H -->|Correction| L
    L -->|Targeted repair| F
    L -->|Stop| I["Report with SHA and open points"]
    H -->|Accepted and requested| R["Release assessment"]
    R --> I
    H -->|Requirement changed| D
    H -->|No release or blocked| I
    I --> J["Clearing blockade or checking merge"]
```

## 02 · Coordination of roles

```mermaid
sequenceDiagram
    actor J as Person
    participant F as Foreman
    participant S as Spec
    participant B as Builder
    participant R as QA and review
    J->>F: Issue labeled factory-ready
    F->>F: Consult specialists as needed
    F->>S: Goal, scope and acceptance criteria
    S-->>J: Draft and spec SHA via Foreman
    alt Revision rejected
        J->>F: Request changes or cancel
        F->>S: Revise or stop
    else Specific SHA approved
        J->>F: PR number and SHA
        F->>B: Approved specification
        B->>R: Head SHA, diff and test results
        loop While a fix is possible and retries remain
            R->>F: Failed check, cause and signature
            F->>B: Diagnosis and remaining attempts
            B->>R: New commit and checks
        end
        R-->>F: Verified SHA and limitations
        F-->>J: Draft for a decision
    end
```

## 03 · Configuration and project review

```mermaid
flowchart TD
    A["config/projects.yaml"] --> C["scripts.sync"]
    B["config/settings.yaml"] --> C
    C --> D["Repository list in factory.yaml"]
    C --> E["Filters of both automations"]
    C --> F["Routing skill with limits"]
    D --> G["Warp liest factory/"]
    E --> G
    F --> G
    A --> H["scripts.projects checks checkout"]
    H --> I["scripts.quality created Plan"]
    I --> J["Optional local run"]
    J --> K["Suite selection and LCOV"]
    J --> L["Limited format correction"]
    K --> M["JSON report"]
    L --> M
```

## 04 · Error correction

```mermaid
flowchart TD
    A["Error on the verified commit"] --> B{"Reproducible and in scope?"}
    B -->|No| C["Blockage or new specification"]
    B -->|Yes| D{"Progress and budget?"}
    D -->|No| C
    D -->|Yes| E["Documentation of the test and cause"]
    E --> F["Targeted correction in the draft"]
    F --> G{"Single test and overall suite"}
    G -->|Failure| A
    G -->|Success| H["Re-examine current commit"]
```

## 05 · Dart CLI

```mermaid
flowchart TD
    A["Dart CLI"] --> B["Registered and local checkouts"]
    A --> C["Test plan and run"]
    A --> D["Project knowledge"]
    B --> E["Check Git origin and package manifest"]
    E --> C
    C --> F["Report with Commit-SHA"]
    F --> G["Run history and analytics"]
    F --> H["Draft release"]
    D --> I["Sources for the specification"]
    A --> J["Shelf server and desktop commands"]
    J --> K["Session and project access"]
    K --> L["Drift board and recovery"]
    K --> M["Flutter checks and release builds"]
    K --> N["Approved jobs and paired nodes"]
```

## 06 · Release prepare

```mermaid
flowchart TD
    A["Clean checkout and report"] --> B{"Project, SHA and mandatory audits valid?"}
    B -->|No| C["Draft blocked"]
    B -->|Yes| D{"Basis is ancestor with changes?"}
    D -->|No| C
    D -->|Yes| E["Version proposal and file list"]
    E --> F["Documentation fragments and PR text"]
    F --> G["Humans checking diff and migration"]
    G --> H["Accept changes and re-test"]
```

## 07 · Project knowledge with sources

```mermaid
flowchart TD
    A["Notes and source files"] --> B{"Checked and hash current?"}
    B -->|No| C["Design, obsolete or withdrawn"]
    B -->|Yes| D["Project or global scope"]
    D --> E["Local FTS5 search with BM25"]
    E --> F["Hits with ID and source"]
    D --> G["Versioned Warp Skill"]
    G --> H["Research and specification"]
```

## 08 · Flutter dashboard

```mermaid
flowchart TD
    A["Flutter · Dart"] --> Auth["Meeting and rights"]
    Auth --> B["Local API"]
    B --> C["Project Register and Worker"]
    B --> D["SQLite Task Table"]
    E["CLI test run"] --> F["JSON report"]
    F --> B
    B --> G["Common standing"]
    G --> A
```

## 09 · Local search

```mermaid
flowchart TD
    G["Checked local checkout"] --> B["Read files from Git-Commit"]
    B --> V["Sections and context vectors"]
    V --> I[("Index per project")]
    Web["Dashboard"] --> Gate{"Session and both releases?"}
    Gate -->|No| Stop["No sources"]
    Gate -->|Yes| H{"Origin and HEAD currently?"}
    CLI["Local CLI"] --> H
    I --> H
    H -->|No| Stop
    H -->|Yes| Rank["Evaluating hits"]
    Rank --> UI["References and lines"]
    Rank --> JSON["JSON for agents"]
```

## 10 · Roles and access rights

```mermaid
flowchart TD
    A["Dashboard request"] --> B{"Valid sitting?"}
    B -->|No| C["401 · Sign in"]
    B -->|Yes| D{"The role allows the action?"}
    D -->|No| E["403 · Access denied"]
    D -->|Yes| F{"Project released?"}
    F -->|No| E
    F -->|Yes| G{"Operation"}
    G -->|Read| H["Filtered data"]
    G -->|Edit card| I["Save card and audit entry"]
```

## 11 · Run analysis and measurement data

```mermaid
flowchart TD
    R["Local running reports"] --> V["Check format and UTC time"]
    V --> F["Filtering the project and period"]
    F --> M{"Appropriate measurement file?"}
    U["usage with Project and SHA"] --> M
    M -->|Yes| P["Validate measured values"]
    M -->|No| A["Grouping runs"]
    P --> A
    A --> D["Diagrams and comparisons"]
    A --> E["CSV and JSON"]
```

## 12 · GitHub sync

```mermaid
flowchart TD
    UI["Selecting the project"] --> API["POST /api/github"]
    API --> Check{"Registered and unlocked?"}
    Check -->|No| Off["Deactivated"]
    Check -->|Yes| Cache{"Response under 60 Seconds old?"}
    Cache -->|Yes| View["Data with UTC time"]
    Cache -->|No| Read["Fixed GraphQL query over gh"]
    Read -->|Success| View
    Read -->|Failure| Old{"Previous search available?"}
    Old -->|Yes| Warn["Marking status as obsolete"]
    Old -->|No| Empty["Check access"]
```

## 13 · Task Board and CLI

```mermaid
flowchart TD
    UI["Flutter-Editor"] --> API["POST /api/tasks"]
    CLI["factory tasks"] --> Board["TaskBoard"]
    API --> Board
    Board --> Check{"Revision current?"}
    Check -->|Yes| Tx["Save the card and event together"]
    Tx --> DB[("SQLite")]
    Check -->|No| Conflict["HTTP 409 or CLI error"]
    Conflict --> Read["Read again and review changes"]
```

## 14 · Update and events

```mermaid
sequenceDiagram
    participant D as Dashboard
    participant A as Local API
    participant F as Report store
    D->>A: Initial request
    A->>F: Check current data
    A-->>D: JSON and ETag
    D->>A: Next request with If-None-Match
    alt Data unchanged
        A-->>D: HTTP 304 with no content
    else Data changed
        A->>F: Read updated records
        A-->>D: HTTP 200 with new data
        D->>D: Compare and display events
    else Connection lost
        D->>D: Keep previous data and increase retry delay
    end
```

## 15 · Run reports

```mermaid
flowchart TD
    A["Local JSON reports"] --> B["Check format and timestamp"]
    B --> C["UTC order"]
    C --> D["CLI with project and status filter"]
    C --> E["100 Latest reports from the API"]
    E --> F["Dashboard with commit search"]
    E --> G["Previous run of the same project"]
    G --> H["Compare the cover"]
    F --> H
```

## 16 · Operating on Mac and Raspberry Pi

```mermaid
sequenceDiagram
    actor J as Developer
    participant M as Mac
    participant P as Raspberry Pi
    participant D as Dashboard
    J->>M: Run checks in a trusted checkout
    M-->>J: JSON report and SHA
    J->>P: Manually transfer reviewed reports
    J->>P: SSH tunnel to local port
    D->>P: Request snapshot through tunnel
    P-->>D: Reports, tasks and configuration
    D->>P: Save updated card status
    P-->>D: Updated board or conflict
```

## 17 · Pilot acceptance

```mermaid
flowchart TD
    A["Issue and Draft-PR"] --> B{"Spec-SHA approved?"}
    B -->|No| C["Testing specifications"]
    C --> B
    B -->|Yes| D["Implement the test and check HEAD"]
    D --> E{"Review and report fit?"}
    E -->|No| D
    E -->|Yes| F["Human acceptance"]
    F -->|Revise| D
    F -->|Stop| S["Pausage"]
    F -->|Approve| G["Manual merger"]
    G --> H{"Order of the order?"}
    H -->|No| X["Deduction blocked"]
    H -->|Yes| I{"Other pilots?"}
    I -->|Yes| A
    I -->|No| J["Pilot proof for release"]
```

## 18 · Cross-project development

```mermaid
flowchart TD
    A["Shared requirements"] --> B{"Valid, cycle-free dependencies?"}
    B -->|No| C["Revise plan"]
    B -->|Yes| D["Package in your own worktree"]
    B -->|Yes| E["App in your own worktree"]
    D --> F["Check package PR and merge manually"]
    E --> G["App-PR with own tests"]
    F --> H{"Previously merged and current status released?"}
    G --> H
    H -->|No| I["Waiting or clarifying findings"]
    H -->|Yes| J["Humans decide about app merge"]
```

## 19 · Target dates 2027

```mermaid
gantt
    title Software Factory 2027 · Target dates
    dateFormat YYYY-MM-DD
    axisFormat %d.%m.
    section Acceptance
    Check foundation :a1, 2027-01-04, 7d
    Check repository boundaries :a2, after a1, 14d
    Test Flutter and Dart :a3, after a2, 14d
    section Development
    Verify role selection :b1, after a3, 14d
    Verify device tests :b2, after b1, 14d
    Test repairs :b3, after b2, 14d
    section Tools
    Review draft releases :c1, after b3, 10d
    Check sources :c2, after c1, 14d
    Test CLI on macOS :c3, after c2, 21d
    section Platform
    Review dashboard :d1, after c3, 28d
    Test Pi and Mac :d2, after d1, 21d
    GitHub pilot :d3, after d2, 28d
    Record package acceptance :d4, after d3, 5d
    Check multiple windows :d5, after d4, 3d
    Check board migration :d6, after d5, 2d
    Reconcile GitHub data :d7, after d6, 2d
    Compare measurements :d8, after d7, 2d
    Test roles and sessions :d9, after d8, 3d
    Verify sources at commit :d10, after d9, 2d
    Review pilot workflow :d11, after d10, 7d
```

## 20 · Target architecture

```mermaid
flowchart TD
    A["Dart CLI"] --> B["Check local repositories"]
    A --> C["Campaign plan"]
    C --> D["Separate worktrees"]
    D -.-> E["GitHub Draft-PRs"]
    E --> F["Reading status check"]
    B --> G["JSON reports"]
    G --> F
    G --> N["Local analysis"]
    N --> H
    G -.-> H["API on Mac or Pi"]
    H --> I["Flutter dashboard"]
    I --> H
    H --> L["Read GitHub data by project"]
    L --> M["GitHub CLI"]
    H --> J["TaskBoard"]
    A --> J
    J --> K[("Cards and events in SQLite")]
```

## 21 · Release Candidate 2.0.0-rc.10

```mermaid
flowchart TD
    A["Clean Checkout and Version"] --> B["Dart tests"]
    B --> C["CLI compile and test"]
    C --> D["Flutter Testing and Web build"]
    D --> E["Checking fonts and licenses"]
    E --> F["Manifest and SHA-256 checksums"]
    F --> G["Acceptance on target equipment"]
    G --> H["Separate release for publication"]
```
