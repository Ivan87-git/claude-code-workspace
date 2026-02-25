# CLAUDE.md

This file gives Claude Code persistent context about this project. Update it as the project evolves.

## Project Overview

A validation system for Tableau Report testing tasks in Microsoft Azure DevOps. Automatically validates work items that describe Tableau feature testing (new charts, filter updates, data consistency, etc.) against quality and completeness standards.

The system ensures that:
- **Test coverage:** All Tableau features (charts, filters, drill-downs, data sources) have clear test cases
- **Acceptance criteria:** Test scenarios are specific, measurable, and properly documented
- **Data validation:** Data consistency checks and expected results are clearly defined
- **Completion criteria:** Pass/fail conditions are unambiguous
- **Task descriptions:** Clear, specific instructions for testers on what and how to test

Validates tasks in Azure DevOps via API integration and provides feedback/reports to improve testing quality.

## Tech Stack

- **Language:** Python 3.11+
- **Azure DevOps API:** azure-devops-python-api
- **Validation:** Custom rules engine (could use pydantic for data validation)
- **API Server:** FastAPI (for webhook/API endpoints if needed)
- **Testing:** pytest
- **Task Runner/Scheduler:** APScheduler (if continuous monitoring needed)

## Project Structure

```
src/
  ├── main.py                          # Entry point
  ├── azure_integration.py             # Azure DevOps API client
  ├── validators/                      # Tableau-specific validation rules
  │   ├── __init__.py
  │   ├── completeness.py              # Check required fields (feature type, test cases, data source)
  │   ├── test_coverage.py             # Validate test scenarios for charts, filters, drill-downs
  │   ├── acceptance_criteria.py       # Verify AC are specific, measurable, testable
  │   ├── data_validation.py           # Check data consistency checks & expected results
  │   ├── tableau_specifics.py         # Tableau-specific concerns (interactive filters, dashboards, calculations)
  │   └── description_quality.py       # Grammar, clarity, tester-friendliness
  ├── rules/                           # Configurable validation rules
  │   ├── default_rules.yaml           # Rule definitions
  │   └── tableau_templates.yaml       # Tableau feature templates & expected test patterns
  └── models.py                        # Data structures for tasks/validation results

tests/                                 # Test files
docs/                                  # Documentation & Tableau validation examples
requirements.txt                       # Python dependencies
.env.example                           # Template for environment variables
```

## Development Workflow

### Branches
- `main` — stable, production-ready code
- `feature/<name>` — new features
- `fix/<name>` — bug fixes

### Common Commands

```bash
# Install dependencies
pip install -r requirements.txt

# Run validation on a single task
python src/main.py --task-id <ID>

# Run validation on all tasks in a project
python src/main.py --project <PROJECT_NAME>

# Run tests
pytest

# Run tests with coverage
pytest --cov=src

# Format code (black)
black src/ tests/
```

## Code Conventions

- **Style:** PEP 8 (use `black` for formatting, `flake8` for linting)
- **Naming:** snake_case for functions and variables, PascalCase for classes
- **Docstrings:** All functions and classes must have docstrings explaining purpose, parameters, and returns
- **Type hints:** Use type hints on all function signatures
- **Imports:** Organize as: stdlib → third-party → local (sorted alphabetically per group)
- **Error handling:** Explicit exceptions with descriptive messages
- **Tests:** Write tests for all new validation rules
- **Comments:** Focus on "why" not "what" — code should be self-documenting

## Environment Variables

Keep these in `.env` (gitignored):

```
AZURE_DEVOPS_ORG_URL=https://dev.azure.com/your-org
AZURE_DEVOPS_PROJECT=your-project-name
AZURE_DEVOPS_PAT=your-personal-access-token
LOG_LEVEL=INFO
```

Instructions:
1. Create `.env` from `.env.example`
2. Generate PAT in Azure DevOps: User settings → Personal access tokens
3. Scopes needed: Work Items (Read & Write), Build (Read)

## Notes for Claude

- **Tests first:** Write pytest tests for every new validator before/alongside implementation
- **Validation rules:** Each validator class must be independent and composable
- **Error messages:** Make validation errors user-friendly and actionable (tell users how to fix)
- **Extensibility:** Design so new rules can be added without modifying existing code
- **Logging:** Use Python logging module (not print statements)
- **Azure DevOps API:** Handle rate limiting and authentication errors gracefully
- **Ask before:** Refactoring existing validation rules or changing the API structure

## Tableau Testing Context

When validating Tableau testing tasks, look for:
- **Feature Type:** Clear identification (chart, filter, drill-down, calculated field, dashboard, data source, etc.)
- **Test Scenarios:** Specific test cases covering normal behavior, edge cases, and error conditions
- **Data Examples:** References to specific data values/ranges being tested
- **Expected Results:** Clear pass/fail criteria (e.g., "Chart shows X when filter = Y")
- **Filter Testing:** All filter types covered (single-select, multi-select, date ranges, etc.)
- **Cross-filter Validation:** Check dashboard interactions are tested
- **Data Consistency:** Verify tasks mention checking data against source
- **Performance:** Tasks for large datasets should mention load time expectations
