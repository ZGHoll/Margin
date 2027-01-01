"""
Packages Margin Tools: Undermine Reals (addon/MarginReals) and uploads it to CurseForge, with Margin Tools as a required dependency. Run by
.github/workflows/release-reals.yml. The work is release_cultivate.py's. DRY_RUN=1 builds the zip and uploads nothing.
It needs Margin Tools 2.1 or newer on players' computers: never release it before that is out.
"""

import release_cultivate

if __name__ == "__main__":
    release_cultivate.main("MarginReals", "curseforge-reals.json", "Undermine Reals")
