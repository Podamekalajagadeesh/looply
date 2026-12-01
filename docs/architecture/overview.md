# LOOPLY Technical Architecture

## 1. Mobile application
- Expo
- React Native
- TypeScript
- Expo Router
- Feature-based project organization

## 2. Backend
Supabase:
- Authentication
- PostgreSQL database
- Row Level Security
- Realtime where justified
- Edge Functions for trusted server operations

## 3. Initial database domains
- profiles
- posts
- comments
- reactions
- polls
- poll_options
- poll_votes
- communities
- community_members
- challenges
- challenge_participations
- follows
- notifications
- reports
- blocks
- moderation_actions

Exact schema and relationships must be reviewed
before database migrations are created.

## 4. Security architecture
- Enable RLS on every exposed user-related table.
- Enforce ownership and authorization in database policies.
- Never ship service-role keys in the application.
- Validate inputs on trusted server boundaries.
- Restrict privileged moderation operations.
- Use database migrations for schema changes.

## 5. Application architecture
- Screens and navigation
- Reusable UI components
- Feature modules
- Data access layer
- Authentication/session layer
- Shared validation and types
- Centralized error handling

## 6. Engineering requirements
- TypeScript strict mode
- Reproducible dependency installation
- Automated tests
- Git commits for verified milestones
- Environment variable documentation
- No hardcoded credentials
