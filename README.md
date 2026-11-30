# The $1 Experiment

**Open the live website:** https://reprochr.github.io/the-dollar-experiment/

A personal fundraising experiment with a transparent goal, progress updates, and an opt-in supporter recognition system.

## Project links

- [Open the live website](https://reprochr.github.io/the-dollar-experiment/)
- [View the Supabase database schema](supabase/schema.sql)

## Current status

- The public website is hosted with GitHub Pages.
- The database schema is prepared for Supabase.
- A live Supabase database has **not** been created or connected yet.
- Payments are **not** enabled. Contributions are not currently being accepted through the website.

## Database setup

The SQL foundation is in [supabase/schema.sql](supabase/schema.sql). It is designed for a hosted Supabase PostgreSQL project and keeps participant and contribution records private by default.

A parent or legal guardian must administer the Supabase account and review the setup, payment provider terms, and any legal or tax responsibilities. Do not put Supabase service-role keys, payment secrets, or other credentials in this public repository or in browser code.

## Privacy and recognition

- Participant profiles are opt-in for public display.
- Contribution amounts remain private by default.
- Public amount display requires both the US$100 unlock condition and each participant's separate explicit consent.
- Only received and verified contributions should count toward the progress total or leaderboard.

---

A personal project by Christian.
