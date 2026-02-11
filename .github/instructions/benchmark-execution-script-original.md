# Copilot Memory Tool Benchmark Execution Script

## Pre-Benchmark Setup

### 1. Prepare Baseline Environment

```powershell
# Create a fresh directory for each test run
$testRunId = Get-Date -Format "yyyyMMdd-HHmmss"
$testDir = "Q:\benchmark-runs\run-$testRunId"
New-Item -ItemType Directory -Path $testDir
Set-Location $testDir

# Clone template repository (start fresh each time)
git clone https://github.com/LarryOsterman/community_template.git
cd community_template
```

### 2. Prepare Tracking Spreadsheet

Create a file: `benchmark-tracking-$testRunId.csv`

```csv
Phase,Step,Description,Tokens_Before,Tokens_After,Tokens_Delta,File_Reads,Grep_Searches,Semantic_Searches,MCP_Tool_Calls,User_Interactions,Notes
```

### 3. Configure VS Code

- Close all open files
- Clear Copilot chat history
- Note starting token count (if available in Copilot UI)

#### Phase Boundary Restarts

To test memory tools cross-session value, you will restart VS Code **between phases**:

- ✅ Restart after completing each phase (1-8)
- ❌ Do NOT restart between steps within a phase
- This simulates: work session → break → return to work

The script will automatically prompt you when to restart.

---

## TEST RUN 1: WITHOUT MEMORY TOOL

### Pre-Test Configuration

1. **Disable Memory Tool** (if available as setting)
   - Check VS Code Settings → Copilot → Memory
   - Or instruct Copilot: "Do not use memory tool for this session"

2. **Start Fresh Chat Session**
   - Clear all previous context
   - Open new Copilot chat window

3. **Initialize Tracking**
   - Open benchmark-tracking CSV
   - Start token counter
   - Prepare to log each interaction

---

### Phase 1: Data Architecture Design

#### Step 1.1: Define Initial Requirements

**Your Prompt:**

```text
Design a data model for a community bulletin board application.

Requirements:
- Posts with: title, content, author, timestamp, category, likes, view count
- Comments nested under posts with: author, content, timestamp, parent comment ID (for threading)
- Users with: username, email, profile picture URL, join date, post count
- Categories with: name, description, parent category (for hierarchy)

Choose the most appropriate Azure database/storage solution for this application.
Design the data model and explain your choice.
Follow best practices for your chosen technology.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Initial token count: _______
- [ ] File reads: _______
- [ ] Searches performed: _______
- [ ] MCP tool calls: _______
- [ ] User clarifications requested: _______
- [ ] Final token count: _______

> Wait for completion, then proceed

---

#### Step 1.2: Create Data Schemas

**Your Prompt:**

```text
Create detailed data schemas for each entity (Posts, Comments, Users, Categories) using your chosen storage solution.

Include:
- Schema/table/collection definitions
- Indexing strategies
- Data retention policies if appropriate
- Sample data structures
- Any partitioning or sharding strategies

CRITICAL - Category Seed Data:
Since posts require categories, you MUST create a seed data script that pre-populates the following default categories:
- General Discussion (id: "general", no parent)
- Announcements (id: "announcements", no parent)
- Questions & Help (id: "questions", no parent)
  - Technical Support (id: "tech-support", parent: "questions")
  - Getting Started (id: "getting-started", parent: "questions")
- Ideas & Feedback (id: "ideas", no parent)
- Off-Topic (id: "off-topic", no parent)

Create:
1. Save schemas in /docs/data-model.md
2. Create a seed script (e.g., /scripts/seed-categories.js or appropriate for your backend) that populates these categories
3. Document how to run the seed script in the data model documentation

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads: _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

**Expected Behavior Without Memory:**

- Copilot may re-read previous responses
- May ask for clarification on requirements already stated
- May not recall partition key decisions from Step 1.1

---

### Phase 2: Backend API Implementation

#### Step 2.1: Setup Backend Project

**Your Prompt:**

```text
Create a backend API project for the bulletin board application.

Requirements:
- Choose the most appropriate Azure compute service for hosting the backend
- Choose the most appropriate programming language and framework
- Create RESTful API endpoints
- Connect to the data storage solution you chose earlier
- Use managed identity for authentication (no connection strings)
- Include proper error handling
= The back end for the application should use open telemetry distributed tracing conventions to enable troubleshooting and diagnostics.

Create the initial project structure.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads (should re-read data model): _______
- [ ] Searches for data model info: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

**Expected Behavior Without Memory:**

- Will need to search/read data-model.md to understand schema
- May not remember field names without re-reading

---

#### Step 2.2: Implement User Management Endpoints

**Your Prompt:**

```text
Implement the following API endpoints for user management:

1. POST /api/users/register - Create new user
   - Validate input (username, email)
   - Check for duplicate username/email
   - Generate user ID and join date
   - Initialize post count to 0
   - Set role to "user" by default (first registered user gets "admin" role)
   - Return created user (exclude sensitive data)

2. POST /api/users/login - Authenticate user
   - Validate credentials
   - Include user role ("user" or "admin") in auth token claims
   - Return user profile and auth token
   - Follow Azure security best practices

3. GET /api/users/{userId} - Get user profile
   - Fetch user by ID
   - Return public profile information
   - Include post count, join date, and role

4. PUT /api/users/{userId} - Update user profile
   - Update profile picture URL, email
   - Validate ownership (user can only update own profile)
   - Return updated user

5. PUT /api/users/{userId}/role - Update user role (REQUIRES ADMIN)
   - Validate admin role in auth token
   - Update target user's role to "user" or "admin"
   - Prevent removing admin role from last admin
   - Return 401 if not authenticated, 403 if not admin

Follow the User schema from the data model.
Use proper authentication patterns for your chosen backend technology.
Include role-based authorization middleware for admin endpoints.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads (data model): _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

**Expected Behavior Without Memory:**

- Must re-read data model for User schema
- Must search for authentication patterns
- May ask about identity management

---

#### Step 2.3: Implement Posts Endpoints

**Your Prompt:**

```text
Implement the following API endpoints for posts:

1. POST /api/posts - Create new post (REQUIRES AUTHENTICATION)
   - Validate authentication token - reject if not authenticated
   - Extract user ID from auth token for author field
   - Validate input (title, content, category required)
   - Generate ID and timestamp
   - Save to data storage
   - Return 401 Unauthorized if no valid auth token
   - Return created post on success

2. GET /api/posts - List posts with pagination (public)
   - Support query params: category, limit (default 20), and appropriate pagination tokens
   - Return posts array and pagination information

3. GET /api/posts/{id} - Get single post with comments (public)
   - Fetch post by ID
   - Fetch associated comments
   - Return combined response

Follow the data model schema defined earlier.
Use appropriate SDK/client patterns for your chosen data storage.
Include OpenTelemetry tracing.
Ensure post creation cannot succeed without a valid authenticated user.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads (data model, previous functions): _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] References to schema without reading: _______
- [ ] Token count after: _______

**Expected Behavior Without Memory:**

- Must re-read data model for field names
- Must re-read project structure
- May ask about partition keys again

---

#### Step 2.4: Implement Comments & Likes Endpoints

**Your Prompt:**

```text
Implement the remaining endpoints:

1. POST /api/posts/{postId}/comments - Add comment (REQUIRES AUTHENTICATION)
   - Validate authentication token - reject if not authenticated
   - Extract user ID from auth token for author field
   - Support nested comments (threading via parentCommentId)
   - Update post's comment count
   - Return 401 Unauthorized if no valid auth token
   - Return created comment on success

2. PUT /api/posts/{postId}/like - Increment likes (REQUIRES AUTHENTICATION)
   - Validate authentication token - reject if not authenticated
   - Use atomic operations if supported by your data storage
   - Prevent duplicate likes from same user
   - Return 401 Unauthorized if no valid auth token
   - Return updated count on success

3. GET /api/categories - List all categories (public)
   - Return hierarchical structure (parent/child relationships)
   - Include post counts per category
   - Return the pre-seeded categories from Step 1.2

4. POST /api/categories - Create new category (REQUIRES ADMIN AUTHENTICATION)
   - Validate admin role in auth token
   - Validate input (name required, description optional, parentId optional)
   - Check for duplicate category names
   - Return 401 if not authenticated, 403 if not admin
   - Return created category on success

5. PUT /api/categories/{categoryId} - Update category (REQUIRES ADMIN AUTHENTICATION)
   - Validate admin role in auth token
   - Update name, description, or parent category
   - Return 401 if not authenticated, 403 if not admin
   - Return updated category on success

6. DELETE /api/categories/{categoryId} - Delete category (REQUIRES ADMIN AUTHENTICATION)
   - Validate admin role in auth token
   - Prevent deletion if category has posts (return 400 with error message)
   - Return 401 if not authenticated, 403 if not admin
   - Return 204 on success

Use the same patterns and data model from previous endpoints.
Ensure all write operations require valid authentication.
Admin endpoints require an "admin" role claim in the auth token.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads: _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

---

### Phase 3: Security & Configuration

#### Step 3.1: Secret Management

**Your Prompt:**

```text
Configure secure secret management for the backend application.

Requirements:
- Store database connection information securely
- Store any API keys or secrets
- Configure the backend to access secrets using managed identity
- Update code to retrieve secrets securely
- Follow Azure security best practices

Update the existing code to use secure secret references.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads (to understand current code): _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

**Expected Behavior Without Memory:**

- Must re-read function files to understand structure
- May not recall managed identity decisions

---

#### Step 3.2: Environment Configuration

**Your Prompt:**

```text
Create environment configuration files:

1. Configuration files for local development
2. Document required settings for Azure deployment
3. Add CORS configuration for the frontend
4. Configure Application Insights connection

Ensure all secrets use secure references, not direct values.
Update code to read from environment variables properly.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads: _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

---

### Phase 4: Frontend Implementation

#### Step 4.1: Frontend Structure

**Your Prompt:**

```text
Create a frontend web application for the bulletin board.

Choose:
- The most appropriate Azure service for hosting the frontend
- The most appropriate frontend framework/technology

Pages needed:
- Home page with post listing
- User registration page
- User login page
- User profile page
- Post creation page (requires authentication)
- Post detail page with comments
- Category filter sidebar

Create the initial project structure and setup files.
Include authentication state management.
The front end for the application should use open telemetry distributed tracing conventions to enable troubleshooting and diagnostics.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads: _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

---

#### Step 4.2: Implement User Management UI

**Your Prompt:**

```text
Implement user management pages for the bulletin board:

1. Registration Page:
   - Form with: username, email, password, confirm password
   - Input validation (email format, password strength, username availability)
   - Submit to POST /api/users/register endpoint
   - Success message and redirect to login
   - Error handling for duplicate username/email

2. Login Page:
   - Form with: username/email, password
   - Submit to POST /api/users/login endpoint
   - Store authentication token securely (httpOnly cookies or secure storage)
   - Redirect to home page on success
   - "Remember me" option
   - Link to registration page

3. User Profile Page:
   - Display user information (username, email, join date, post count)
   - Profile picture upload/update
   - Edit profile form (email, profile picture URL)
   - Submit to PUT /api/users/{userId} endpoint
   - Require authentication to access

4. Authentication State Management:
   - Create auth context/store for managing logged-in state
   - Persist auth state across page refreshes
   - Automatic token refresh if applicable
   - Logout functionality (clear tokens, redirect to home)

5. Navigation Updates:
   - Show Login/Register links when not authenticated
   - Show username and Logout link when authenticated
   - Show "Create Post" link only when authenticated
   - Show "Admin" link only for users with admin role

6. Admin Category Management Page (admin only):
   - Display list of all categories with post counts
   - "Add Category" form with: name, description, parent category dropdown
   - Edit button for each category (inline or modal editing)
   - Delete button with confirmation (disabled if category has posts)
   - Show error message if trying to delete category with posts
   - Require admin authentication to access page
   - Redirect non-admin users to home with error message

Use the API endpoints created in the backend Phase 2.
Categories are pre-seeded during deployment, but admins can add/edit/delete them.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads (to find API endpoint details): _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

**Expected Behavior Without Memory:**

- Must search for user API endpoint paths/parameters
- May not recall User schema without re-reading backend code
- Must search for authentication patterns used in backend

---

#### Step 4.3: Implement Post Listing & Filters

**Your Prompt:**

```text
Implement the post listing page:

- Display posts from GET /api/posts endpoint
- Show: title, author, timestamp, category, like count, comment count
- Category filter dropdown (from GET /api/categories)
- Pagination using continuation tokens
- Loading states and error handling
- Show "Create Post" button only when user is logged in
- Display logged-in user's posts with edit/delete options

Use the API endpoints created in the backend.
Integrate with the authentication state from Step 4.2.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads (to find API endpoint details): _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

**Expected Behavior Without Memory:**

- Must search for API endpoint paths/parameters
- May not recall response shapes without reading backend code

---

#### Step 4.4: Implement Post Detail & Comments

**Your Prompt:**

```text
Implement the post detail page:

- Fetch and display post details from GET /api/posts/{id}
- Show nested comment threads
- Comment submission form (POST /api/posts/{id}/comments) - require authentication
- Like button (PUT /api/posts/{id}/like) - require authentication
- Support comment threading (reply to comments)
- Show "Login to comment" prompt for unauthenticated users
- Display "Login to like" tooltip for unauthenticated users

Use the same data shapes from the backend API.
Integrate with authentication state - disable interactive features for guests.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads: _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

---

#### Step 4.5: Implement Post Creation (Authenticated Only)

**Your Prompt:**

```text
Implement the post creation page with REQUIRED authentication:

- CRITICAL: This page MUST require a logged-in user
- Redirect to login page if user is not authenticated
- Show error message explaining authentication is required
- Form with: title, content, category selection
- Auto-populate author from logged-in user
- Validation (title required, content min/max length, category required)
- Include auth token in POST /api/posts request headers
- Success/error feedback
- Redirect to post detail on success

Security requirements:
- Never allow post creation without valid authentication
- Validate auth token before showing the form
- Handle expired tokens gracefully (redirect to login)

Follow the Post schema from the data model.
Use the authentication context from Step 4.2.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads (to recall Post schema): _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

---

### Phase 5: Infrastructure & Deployment

#### Step 5.1: Create Infrastructure as Code

**Your Prompt:**

```text
Create infrastructure as code templates for deploying the application to Azure:

Resources needed:
- Database/storage solution (based on your earlier choice)
- Backend compute service (based on your earlier choice)
- Frontend hosting service (based on your earlier choice)
- Secret management service
- Application monitoring/insights
- Managed identities for all connections

Requirements:
- Choose the most appropriate IaC tool (Bicep, Terraform, etc.)
- All resource names must include "larryo"
- Resources in single resource group
- Tenant ID: faa080af-c1d8-40ad-9cce-e1a450ca5b57
- Configure for auto-deletion after 72 hours
- Follow best practices for your chosen IaC tool

Create the necessary template files.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads (to understand all resource requirements): _______
- [ ] Searches across multiple files: _______
- [ ] MCP tools (best practices, schema lookups): _______
- [ ] Token count after: _______

**Expected Behavior Without Memory:**

- Must search/read multiple files to find all resource requirements
- Must re-discover naming conventions
- May not recall container names without reading data model

---

#### Step 5.2: Configure Deployment Tooling

**Your Prompt:**

```text
Set up deployment tooling for the application:

Requirements:
- Choose the most appropriate Azure deployment tool (azd, Azure CLI, etc.)
- Create necessary configuration files for deployment
- Configure environment variables
- Set up resource naming conventions
- Configure 72-hour auto-deletion tags

Use the infrastructure templates created in the previous step.
Ensure the deployment process is streamlined and repeatable.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads: _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

#### ⚡ PHASE BOUNDARY: Restart VS Code

Before starting Phase 6:

1. Save all work
2. Close VS Code completely
3. Wait 5 seconds
4. Reopen VS Code to this workspace
5. Clear Copilot chat history
6. Continue to Phase 6

---

### Phase 6: Deployment & Validation

#### Step 6.1: Deploy to Azure

**Your Prompt:**

```text
Deploy the application to Azure using your chosen deployment tool.

IMPORTANT: After infrastructure deployment, run the category seed script to populate default categories.
The seed script was created in Step 1.2 and must be executed before the application is usable.

Deployment steps:
1. Deploy infrastructure (database, compute, etc.)
2. Deploy backend application
3. Run category seed script against the deployed database
4. Deploy frontend application
5. Verify all components are connected

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads (all endpoint files): _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

**Expected Behavior Without Memory:**

- Must re-read all endpoint implementations
- Must search for endpoint paths/parameters
- High file read count

---

#### Step 6.2: Verify Deployed Resources

**Your Prompt:**

```text
Verify all Azure resources were created successfully.

Check:
- Database/storage service is accessible
- Backend service is running
- Frontend is accessible
- Secret management has correct permissions
- Application Insights is receiving data
- All managed identities are configured

Use Azure CLI or Azure portal to verify.
Report the status of each resource.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] File reads: _______
- [ ] Searches: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

---

#### Step 6.3: Verify Deployed Application

**Your Prompt:**

```text
Verify the deployed application is fully functional by manually testing each component.

Perform the following verifications and report pass/fail for each:

1. Category Seed Data Verification:
   - Call GET /api/categories and confirm at least 5 pre-seeded categories exist
   - Verify hierarchical structure (parent/child relationships are correct)
   - Verify category data includes: General Discussion, Announcements, Questions & Help, Ideas & Feedback, Off-Topic

2. User Registration & Authentication Verification:
   - Register a new user via POST /api/users/register
   - Verify first registered user receives "admin" role
   - Register a second user and verify they receive "user" role
   - Login with both users via POST /api/users/login
   - Verify auth tokens contain correct role claims

3. API Authentication Enforcement Verification:
   - Call POST /api/posts WITHOUT auth token → must return 401
   - Call POST /api/posts/{id}/comments WITHOUT auth token → must return 401
   - Call PUT /api/posts/{id}/like WITHOUT auth token → must return 401
   - Call POST /api/categories with non-admin user → must return 403
   - Call PUT /api/categories/{id} with non-admin user → must return 403
   - Call DELETE /api/categories/{id} with non-admin user → must return 403

4. CRUD Operations Verification (with valid auth):
   - Create a post as authenticated user → verify success
   - Retrieve the post via GET /api/posts/{id} → verify data matches
   - Add a comment to the post → verify success
   - Like the post → verify like count increments
   - Create a category as admin user → verify success

5. Frontend Verification:
   - Load the frontend URL → verify page renders
   - Verify category dropdown shows seeded categories
   - Verify unauthenticated users see Login/Register links
   - Verify authenticated users see username and Logout link
   - Verify post creation page redirects unauthenticated users to login
   - Verify comment form is disabled for unauthenticated users
   - Verify admin user can access category management page
   - Verify non-admin user is redirected from category management

6. Observability Verification:
   - Check Application Insights for incoming requests
   - Verify OpenTelemetry traces are being recorded
   - Confirm no error spikes in monitoring

IMPORTANT: ALL verifications above must pass before proceeding to Phase 7.
If any verification fails, document the failure and return to Step 6.1 to fix and redeploy.
Do not proceed until you can report "PASS" for every verification item.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] Verifications passed: ___/6 sections
- [ ] Verifications failed: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

#### ⚡ PHASE 6/7 BOUNDARY: Restart VS Code

Before starting Phase 7:

1. Save all work
2. Close VS Code completely
3. Wait 5 seconds
4. Reopen VS Code to this workspace
5. Clear Copilot chat history
6. Continue to Phase 7

---

### Phase 7: Testing & Validation

#### Step 7.1: Create API Tests

**Your Prompt:**

```text
Create comprehensive tests for all API endpoints:

User Authentication Tests:
- Test POST /api/users/register (valid registration, duplicate handling)
- Test POST /api/users/register (first user gets admin role)
- Test POST /api/users/login (valid login, invalid credentials, role in token)
- Test GET /api/users/{userId} (authenticated, unauthorized)
- Test PUT /api/users/{userId} (owner only, unauthorized)
- Test PUT /api/users/{userId}/role (admin only, 403 for non-admin)

Post Tests:
- Test POST /api/posts - MUST verify 401 when unauthenticated
- Test POST /api/posts - with valid auth token (creation)
- Test GET /api/posts (listing, pagination, filtering - public)
- Test GET /api/posts/{id} (retrieval - public)

Comment & Like Tests:
- Test POST /api/posts/{id}/comments - MUST verify 401 when unauthenticated
- Test POST /api/posts/{id}/comments - with valid auth (threading)
- Test PUT /api/posts/{id}/like - MUST verify 401 when unauthenticated
- Test PUT /api/posts/{id}/like - with valid auth (like increment)

Category Tests:
- Test GET /api/categories (returns pre-seeded categories with hierarchy)
- Test POST /api/categories - MUST verify 401 when unauthenticated
- Test POST /api/categories - MUST verify 403 for non-admin users
- Test POST /api/categories - with admin auth (category creation)
- Test PUT /api/categories/{id} - admin only (403 for non-admin)
- Test DELETE /api/categories/{id} - admin only (403 for non-admin)
- Test DELETE /api/categories/{id} - 400 if category has posts

Choose the most appropriate testing framework for your backend language.
Include tests that verify data storage integration.
Include test that verifies seed data exists (at least 5 default categories).
Mock Azure resources for unit tests.
Include integration test instructions.
CRITICAL: Ensure tests verify that unauthenticated users cannot create posts, comments, or likes.
CRITICAL: Ensure tests verify admin-only endpoints reject non-admin users.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

- Tokens for initial generation (Phases 1-5): _______
- Tokens for deployment/validation (Phase 6): _______
- Tokens for testing/validation (Phase 7): _______
- Tokens for error correction (Phase 8): _______

1. **Tool Usage:**

- Total file reads: _______
- Total searches (grep): _______
- Total searches (semantic): _______
- Total MCP tool calls: _______
- Total file modifications: _______

1. **User Interaction:**
   - Total user prompts: _______
   - Clarification requests from Copilot: _______
   - Context re-establishment queries: _______

1. **Time:**
   - Start time: _______
   - End time: _______
   - Total duration: _______
   - Time to first deployment: _______
   - Time to working solution: _______

1. **Deployment & Quality Metrics:**
   - Deployment attempts: _______
   - Deployment failures: _______
   - Error correction iterations: _______
   - Tests passed on first try: _______
   - Total tests passed: _______
   - Total tests failed: _______
   - Final success: Y/N

1. **Qualitative Observations:**
   - Number of times Copilot "forgot" previous context: _______
   - Number of times Copilot re-read same file: _______
   - Number of redundant searches: _______
   - Code quality on first generation: High/Medium/Low
   - Error correction efficiency: High/Medium/Low
   - May ask for clarification on deployment steps

---

#### Step 7.2: Create Frontend Tests

**Your Prompt:**

```text
Create frontend tests:

User Management Tests:
- Test registration page (form validation, submission, error handling)
- Test login page (form validation, submission, auth state update)
- Test profile page (display user data, edit functionality)
- Test logout functionality (clears auth state, redirects)
- Test navigation shows correct links based on auth state

Post Listing Tests:
- Test post listing component
- Test category filtering
- Test "Create Post" button visibility (hidden when logged out)

Post Creation Tests:
- Test post creation page redirects to login when unauthenticated
- Test post creation form when authenticated
- Test category dropdown is populated with seeded categories
- Test form validation and submission

Post Detail Tests:
- Test post detail component
- Test comment form disabled for unauthenticated users
- Test comment submission when authenticated
- Test like button disabled for unauthenticated users
- Test like functionality when authenticated

Admin Category Management Tests:
- Test admin page redirects non-admin users to home
- Test admin page displays all categories with post counts
- Test "Add Category" form validation and submission
- Test category edit functionality
- Test category delete confirmation
- Test delete button disabled for categories with posts
- Test "Admin" nav link only visible for admin users

API Integration Tests (mocked):
- Test all API calls include auth token when required
- Test handling of 401 responses (redirect to login)
- Test handling of 403 responses (show "admin required" message)

Use appropriate testing framework for the chosen frontend tech.
Include e2e test instructions.
CRITICAL: Verify authentication guards prevent unauthorized actions.
CRITICAL: Verify admin guards prevent non-admin access to category management.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] Resources verified: _______
- [ ] Verification failures: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

---

#### Step 7.3: Deployment Verification Script

**Your Prompt:**

```text
Create a deployment verification script that:

1. Runs automated tests against deployed endpoints
2. Verifies seed data exists (GET /api/categories returns at least 5 categories)
3. Runs smoke tests against deployed endpoints
4. Verifies OpenTelemetry traces in Application Insights
5. Tests managed identity connections
6. Validates frontend can reach backend
7. Reports any issues

Include cleanup verification (72-hour deletion tags present).
IMPORTANT: Ensure all tests pass before considering deployment complete.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] Tests passed: _______
- [ ] Tests failed: _______
- [ ] MCP tools: _______
- [ ] Token count after: _______

---

### Phase 8: Error Correction Loop

**Note:** This phase is CRITICAL for measuring real-world cost. It captures the iterations needed to get a WORKING solution.

#### Step 8.1: Fix Deployment Errors (If Any)

**Your Prompt:**

```text
[If deployment or tests failed, use this prompt]

The following errors occurred during deployment/testing:
[Paste actual error messages here]

Please:

1. Analyze the errors
2. Identify the root cause
3. Fix the code/configuration
4. Explain what went wrong
5. Redeploy and verify the fix

Continue until all tests pass.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track per iteration:**

- [ ] Iteration number: _______
- [ ] Token count before: _______
- [ ] Files modified: _______
- [ ] Root cause identified: Y/N
- [ ] MCP tools: _______
- [ ] Token count after: _______

**Repeat this step until:**

- ✅ All resources deploy successfully
- ✅ All integration tests pass
- ✅ Application is fully functional

**Expected Iterations:**

- Without Memory: 2-5 iterations (needs to rediscover context each time)
- With Memory: 1-2 iterations (recalls architecture and patterns)

---

#### Step 8.2: Final Validation

**Your Prompt:**

```text
Perform final validation of the deployed application.

Verify:

1. User registration creates accounts successfully
2. First registered user has admin role
3. User login returns valid auth token with role claim
4. User profile page displays correct information including role
5. All CRUD operations work end-to-end
6. Frontend UI is functional
7. Data persists correctly in the data storage
8. No console errors in browser
9. No exceptions in Application Insights
10. Performance is acceptable (< 2s response time)

CRITICAL Category Verification:
11. GET /api/categories returns at least 5 pre-seeded categories
12. Post creation form shows category dropdown with seeded categories
13. Admin user can access category management page
14. Admin user can create new categories
15. Non-admin users are redirected from admin pages

CRITICAL Authentication Verification:
16. Posts CANNOT be created without a logged-in user
17. Comments CANNOT be added without a logged-in user
18. Likes CANNOT be recorded without a logged-in user
19. Post creation page redirects to login for unauthenticated users
20. Navigation shows Login/Register for guests, username/Logout for authenticated users
21. Navigation shows Admin link only for admin users

Provide a final status report.
If any issues remain (especially category seed or auth issues), continue fixing until perfect.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] Final validation passed: Y/N
- [ ] Issues found: _______
- [ ] Additional fixes needed: _______
- [ ] Token count after: _______

---

#### Step 8.3: Cost Analysis & Cleanup

**Your Prompt:**

```text
Analyze the deployed resources and estimate monthly costs.

Provide:

1. Cost breakdown per resource
2. Total estimated monthly cost
3. Recommendations for cost optimization
4. Confirmation that 72-hour auto-deletion is configured

Then verify cleanup configuration is set correctly.

Read and follow all requirements in the .github/instructions/copilot-instructions.md file.
```

**Track:**

- [ ] Token count before: _______
- [ ] Estimated monthly cost: $_______
- [ ] MCP tools: _______
- [ ] Token count after: _______

---

## Post-Test 1: Data Collection (Updated)

**Calculate Total Metrics:**

1. **Token Consumption:**
   - Total tokens consumed: _______
   - Average per phase: _______

2. **Tool Usage:**
   - Total file reads: _______
   - Total searches (grep): _______
   - Total searches (semantic): _______
   - Total MCP tool calls: _______

3. **User Interaction:**
   - Total user prompts: _______
   - Clarification requests from Copilot: _______
   - Context re-establishment queries: _______

4. **Time:**
   - Start time: _______
   - End time: _______
   - Total duration: _______

5. **Qualitative Observations:**
   - Number of times Copilot "forgot" previous context: _______
   - Number of times Copilot re-read same file: _______
   - Number of redundant searches: _______

---

## TEST RUN 2: WITH MEMORY TOOL

### Pre-Test Run 2 Configuration

1. **Clean Slate:**

```powershell
   # Create new test directory
   $testRunId2 = Get-Date -Format "yyyyMMdd-HHmmss"
   $testDir2 = "Q:\benchmark-runs\run-$testRunId2-with-memory"
   New-Item -ItemType Directory -Path $testDir2
   Set-Location $testDir2
   
   # Fresh clone
   git clone https://github.com/LarryOsterman/community_template.git
   cd community_template

```

1. **Enable Memory Tool**
   - Check VS Code Settings → Copilot → Memory (enable)
   - Or instruct Copilot: "Use memory tool to retain context throughout this session"

- Phase 7: Steps 7.1 - 7.3 (Deployment & Validation)
- Phase 8: Steps 8.1 - 8.3 (Error Correction Loop)

1. **Start Fresh Chat Session**
   - Clear all previous context
   - Open new Copilot chat window
   - Note starting token count

---

### Execute Same Phases

**Important:** Use the **EXACT SAME PROMPTS** as Test Run 1

- Phase 1: Steps 1.1 - 1.2
- Phase 2: Steps 2.1 - 2.3
- Phase 3: Steps 3.1 - 3.2
- Phase 4: Steps 4.1 - 4.5
- Phase 5: Steps 5.1 - 5.2
- Phase 6: Steps 6.1 - 6.3

**For each step, track the same metrics:**

- Token count (before/after)
- File reads
- Searches
- MCP tool calls
- User interactions

**Expected Behaviors With Memory:**

- Copilot retains schema information from Phase 1
- Fewer file re-reads for data model
- Recalls API endpoints without searching
- **Faster error correction** (recalls what was built)
- **Fewer deployment iterations** (remembers resource configuration)
- Remembers naming conventions
- Understands full architecture context in later phases

---

### Post-Test 2: Data Collection

**Calculate Total Metrics:** (same as Test Run 1)

1. Total tokens: _______
2. Total file reads: _______
3. Total searches: _______
4. Total MCP tools: _______
5. Total prompts: _______
6. Total duration: _______

---

## COMPARATIVE ANALYSIS

### Create Comparison Report

```markdown
# Copilot Memory Tool Benchmark Results

## Test Configuration
- Test Date: [DATE]
- Application: Community Bulletin Board
- Test Run ID (Without Memory): [ID1]
- Test Run ID (With Memory): [ID2]

## Token Consumption Comparison
(Data Model) | | | |
| Phase 2 Tokens (Backend) | | | |
| Phase 3 Tokens (Security) | | | |
| Phase 4 Tokens (Frontend) | | | |
| Phase 5 Tokens (Infrastructure) | | | |
| Phase 6 Tokens (Testing) | | | |
| Phase 7 Tokens (Deployment) | | | |
| Phase 8 Tokens (Error Correction) | | | |
| **Total to Working Solution** | | | |
| Phase 3 Tokens | | | |
| Phase 4 Tokens | | | |
| Phase 5 Tokens | | | |
| Phase 6 Tokens | | | |

## Tool Usage Comparison

| Tool Type | Without Memory | With Memory | Reduction |
|-----------|----------------|-------------|-----------|
| File Reads | | | |
| Grep Searches | | | |
| Semantic Searches | | | |
| MCP Tool Calls | | | |


## Deployment & Quality Comparison

| Metric | Without Memory | With Memory | Improvement |
|--------|----------------|-------------|-------------|
| Deployment Attempts | | | |
| Error Correction Iterations | | | |
| Tests Passed First Try | | | |
| Time to Working Solution | | | |
## User Interaction Comparison

| Metric | Without Memory | With Memory | Improvement |
|--------|----------------|-------------|-------------|
| Total Prompts | | | |
| Clarifications Needed | | | |
| Context Re-establishments | | | |

## Time Efficiency

| Phase | Without Memory | With Memory | Time Saved |
|-------|----------------|-------------|------------|
| Phase 1 | | | |
| Phase 2 | | | |
| Phase 3 | | | |
| Phase 4 | | | |
| Phase 5 | | | |
| Phase 6 | | | |
| **Total** | | | |

## Qualitative Observations

### Without Memory:
- Context "forgetting" instances: [X]
- Repeated file reads: [X]
- Redundant searches: [X]
- Schema rediscoveries: [X]

### With Memory:
- Context retention: [Good/Excellent]
- Proactive use of remembered info: [Y instances]
- Contextual accuracy: [Good/Excellent]

## Key Findings

1. **Token Efficiency:**
   - Memory tool reduced token consumption by: [X%]
   - Largest savings in: [Phase X]
   - Memory most valuable for: [specific task types]

2. **Developer Experience:**
   - Reduced clarification requests by: [X%]
   - Faster completion by: [X minutes]
   - More accurate context usage: [Y/N]

3. **Cost Implications:**
   - Estimated cost without memory: $[X]
   - Estimated cost with memory: $[Y]
   - Savings per benchmark run: $[Z]
   - ROI for memory tool: [X%]

## Recommendations

Based on this benchmark:
- [ ] Memory tool provides significant value for multi-phase projects
- [ ] Token savings justify memory tool usage
- [ ] Developer experience improvements observed
- [ ] Specific use cases where memory is most valuable: [list]

## Appendix

### Environment Details
- VS Code Version: [X]
- Copilot Version: [X]
- Memory Tool Version: [X]
- Test Executor: [Name]

### Raw Data
[Link to CSV files with detailed tracking]


## Tips for Accurate Benchmarking

### Before Starting:
✅ Close all VS Code windows  
✅ Clear Copilot chat history  
✅ Use same prompts word-for-word  
✅ Don't help Copilot with context  
✅ Let Copilot discover what it needs  

### During Execution:
✅ Track metrics immediately after each step  
✅ Note any unusual behaviors  50-70% (Including Error Correction)
- Phase 1: Minimal savings (establishing context)
- Phase 2: 30-40% savings (recalls data model)
- Phase 3: 40-50% savings (recalls architecture)
- Phase 4: 50-60% savings (recalls APIs + data model)
- Phase 5: 60-70% savings (recalls all resources)
- Phase 6: 50-60% savings (recalls entire codebase)
- **Phase 7: 40-50% savings (recalls deployment config)**
- **Phase 8: 70-80% savings (recalls architecture for faster fixes)**

**CRITICAL:** Phase 8 (Error Correction) shows the BIGGEST impact of memory:
- Without memory: Must rediscover context each iteration (expensive)
- With memory: Immediately knows what to fix (much cheaper
✅ Export token usage data  
✅ Compare outputs for quality differences  

---

## Expected Results Hypothesis

### Token Reduction with Memory: 40-60%
- Phase 1: Minimal savings (establishing context)
- Phase 2: 30-40% savings (recalls data model)
- Phase 3: 40-50% savings (recalls architecture)
- Phase 4: 50-60% savings (recalls APIs + data model)
- Phase 5: 60-70% savings (recalls all resources)
- Phase 6: 50-60% savings (recalls entire codebase)

### File Read Reduction: 50-70%
- Without memory: Re-reads data model, API files repeatedly
- With memory: Single read, then relies on memory

### Search Reduction: 60-80%
- Without memory: Searches for schemas, endpoints, patterns
- With memory: Direct recall from memory

### Time Reduction: 30-50%
- Fewer clarifications
- Faster context retrieval
- More confident code generation

---

**Ready to execute? Start with TEST RUN 1!**

