# LocalStack guide

LocalStack imitates AWS inside Docker. This runs the whole pipeline (S3, IAM, EC2,
deployment and backup) without an AWS account. It isn't real hosting: everything
disappears when it stops, and the site has no public address.

The EC2 instance is a Docker container, not a virtual machine. The setup, deploy and
backup scripts are the same ones used on real AWS.

## Set up

1. Get the free [LocalStack Student plan](https://www.localstack.cloud/localstack-for-students)
   through the GitHub Student Developer Pack. The Hobby plan isn't enough, because its
   EC2 instances don't actually run.
2. Copy your token from <https://app.localstack.cloud/workspace/auth-tokens>.
   Use a CI token if the page offers one.
3. In the repository, open **Settings** > **Secrets and variables** > **Actions**:
   - **Secrets** tab: add `LOCALSTACK_AUTH_TOKEN` with the token
   - **Variables** tab: add `DEPLOY_TARGET` with the value `localstack`
4. Push a change to `main`, or re-run the latest workflow from the **Actions** tab.

The `deploy-localstack` log shows each step. A screenshot of the running site is saved
under **Artifacts** on the run's summary page.

## Live demo in a Codespace

Add the token as a Codespaces secret for this repository (your GitHub **Settings** >
**Codespaces**), start a new Codespace, and run:

```bash
bash deploy/localstack/run.sh
```

The commit you have checked out must already be pushed to GitHub. When it finishes, open
the port from the last line in the **Ports** tab. The site works until the Codespace stops.

## Switch to real AWS

Follow [DEPLOYMENT.md](DEPLOYMENT.md), which ends by changing `DEPLOY_TARGET` to `aws`.
