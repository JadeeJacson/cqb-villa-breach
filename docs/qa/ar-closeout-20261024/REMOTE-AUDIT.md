# Remote pre-merge audit

- Work commit: 910ebd0a903403d9f1f7b2dc03721f86f4bbb3ca on original PR #57 branch.
- Native input vs GitHub blob SHA: AR view/profile, production director, weapon data and manager match exactly.
- PR get_files: 78 changed files; 56 added-file patches match the submitted payload exactly. No unrelated weapon/map source changes in diff.
- GitHub combined status: pending, total_count 0, statuses empty. This does NOT establish CI success.
- GitHub check-runs read returned 403 Resource not accessible by personal access token. No workaround or security change; CI checks cannot be certified from this session.
- User explicitly authorized ordinary main merge; no branch protection bypass or force-push requested/performed. Required server merge policy remains authoritative.

Main publication is subject to the actual merge response. The tool commit projection does not expose raw parents, so no fabricated parent-hash verification is claimed.
