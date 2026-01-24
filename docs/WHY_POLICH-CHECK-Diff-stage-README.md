# approve_policies

1. The atlantis approve_policies Command Requires the policy_check Stage
The manual override functionality (using atlantis approve_policies) is strictly tied to the policy_check stage in the Atlantis engine.
Plan Stage: If you run your script in the plan stage and it fails, Atlantis treats it as a failed plan. There is no mechanism to "approve" a failed plan via a comment.
Policy Check Stage: If the script fails here, Atlantis puts the PR into a "Policy Failed" state. Only in this specific state is the approve_policies command active, allowing authorized owners to bypass the failure.
2. Breaking the "Gated" Workflow
By moving policies to the plan stage, you lose the granular "Success/Failure" status indicators in your VCS (GitHub/GitLab).
Separate Stages: You get a plan status (Is the Terraform valid?) and a policy_check status (Is the infrastructure compliant?).
Merged Stages: A policy violation will simply show the entire plan as failed. This makes it harder for the team to distinguish between a syntax error in Terraform and a security policy violation.
3. Apply Requirements Logic
In version 0.37.1, Atlantis automatically enforces a hidden requirement that policies must pass before an apply can proceed.
If you move your custom script to plan, Atlantis will still try to run its internal policy_check stage afterward.
Since your internal engine might not be configured with the same logic as your custom script, you risk a "double failure" or confusing "Passed" statuses where you don't want them.
