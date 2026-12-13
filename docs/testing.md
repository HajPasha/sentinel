# Testing Sentinel

[Compatibility results](compatibility.md) · [Setup profiles](automation.md) · [Recovery](audit.md)

For the review candidate, use the [download and verification procedure](release-draft.md) before running code. The quick check below pins the same script by digest.

## On an existing server

Use a regular account. This example downloads the tested script to a new private directory and checks its SHA-256 before running it. The download needs network access. The self-test and the default profile preview use local data. They require no sudo, install no packages and leave system settings alone.

```bash
(
  set -eu
  work=$(mktemp -d)
  cd "$work"
  printf 'Private test directory: %s\n' "$work"
  curl -fsSL https://raw.githubusercontent.com/HajPasha/sentinel/3275e398ac2c191073232221c837df9d4e916b22/dist/sentinel.sh -o sentinel.sh
  echo '28d57ac33b48a9170b7f55553d9978194144025c64d1c4cd4849e8e3674fe832  sentinel.sh' | sha256sum -c -
  bash sentinel.sh --self-test
  bash sentinel.sh --config-example > sentinel.ini
  bash sentinel.sh --config sentinel.ini --dry-run
)
```

Look for `sentinel.sh: OK`, `PASS Local preflight complete. No changes applied.` and `No changes needed.` The recipe leaves the two files in the printed directory. A checksum mismatch stops execution. The command above checks only the digest. Verify the signed build provenance before installation. The digest checks the bytes against the value published here. Trust in that value still depends on the source of this guide.

If the preflight fails, check the platform and any missing commands it names. A passing result means the basic tools, resource readings and keep-everything setup plan worked. Read any `NOTE` lines separately. Package downloads, remote access and recovery require separate tests.

To preview the wizard, enter the printed directory after verification and run `bash sentinel.sh --setup --dry-run` with Whiptail already installed. Starting the ordinary menu can install Whiptail. For a local inventory use `bash sentinel.sh --info`. Remove hostnames, addresses, keys and other identifiers before sharing output.

### Check existing swap

```bash
free -h
swapon --show
sysctl vm.swappiness
```

For example, an active 2 GiB `/swapfile` can appear as 2047 MiB in the report because of rounding and metadata. `No Sentinel-managed swap file` is expected for a file created independently. If the current allocation meets your needs, leave it in place. Creating a managed file would add capacity.

## Without a spare server

Open [Actions → Check Sentinel](https://github.com/HajPasha/sentinel/actions/workflows/test.yml) with repository write access. Select **Run workflow**, choose **main** and confirm **Run workflow**. Open the new run to inspect individual jobs. This runs on disposable GitHub-hosted machines. No VPS address, private keys or server credentials are needed. Never run the scripts in `tests/integration/` directly on a live server.

Look for six `unattended-setup` jobs, four `debian` jobs and one each for `check`, `ssh-recovery`, `protection` and `swap-reboot`. Starting with the v0.10 development workflow, PRs also run the matrix. Two additional jobs check workflow policy and aggregate the results. See [the results and limits of each job](compatibility.md).

## On a disposable VM only

1. Use a fresh VM with console access, no production data or secrets and a snapshot you can restore. For the swap scenario, use Ubuntu 24.04 AMD64, 2 GiB RAM, an ext4 root disk with at least 4 GiB free and no existing swap. Check `df -h /`, `swapon --show`, `sysctl vm.swappiness` and `timedatectl show -p Timezone --value` before starting.
2. Run the verified download above and enter the directory it prints. Inspect the script before using sudo. Edit `sentinel.ini` to use `apt = keep`, `tools = admin` and `timezone = Asia/Tehran`. Preview the [setup profile](automation.md). Missing tools trigger an APT refresh. If the proposed changes are correct, run `sudo bash sentinel.sh --config sentinel.ini --unattended`. Verify the zone and check that another dry run says `No changes needed.`
3. Run `bash sentinel.sh --swap`. Choose **Create or resize**, enter 2048 MiB and review the plan. Reopen **Swappiness** to set 20 for this test. Check the three swap commands above, then reboot the disposable VM. Reconnect and verify the same swap file is active and swappiness is still 20.
4. Resize the managed file to 512 MiB, verify its new size, then choose **Remove managed**. Check `swapon --show` again. Use `bash sentinel.sh --restore` to review and restore the swappiness transaction. Compare the result with your baseline. Package installs require separate recovery. Restore the snapshot or discard the VM when finished.
5. For separate [SSH](ssh.md) and [firewall](security.md) trials, start with a clean snapshot, working console and two independent SSH connections. Keep the original open and test a fresh login after each change. Follow the trial instructions. Never reboot during a pending trial. A provider firewall may behave differently from a local test.

## Access and interruption checks for 0.15

Use **Check Sentinel** on a reviewed branch. Keep these tests on disposable GitHub-hosted VMs. The [access fixture](../tests/integration/access.sh) refuses the initial network or mount namespace. It checks that only loopback exists, starts a separate sshd with temporary keys, pins the host key and checks sudo. It enables UFW from the generated installer, rejects confirmation from the original shell and confirms through a new connection. A second trial adds an example rule, lets a real 20-second timer expire and checks removal and reconnection. The production interval remains five minutes.

See [unshare namespaces](https://manpages.debian.org/trixie/util-linux/unshare.1.en.html), [nsenter target](https://manpages.debian.org/trixie/util-linux/nsenter.1.en.html) and [systemd-run timer options](https://manpages.debian.org/trixie/systemd/systemd-run.1.en.html). The test wrapper shortens the timer and re-enters the private namespaces before invoking the generated recovery script. Loopback traffic does not exercise external packet filtering. The separate SSH job tests a listener change. Provider networks, live OTP and combined external migration still require an isolated VM with a console.

The [maintenance fixture](../tests/maintenance.py) delivers TERM to the worker in a temporary filesystem during simulated swap allocation. It checks the original fstab and swap list and confirms cleanup. It also tests insufficient space, failed verification, denied writes and a busy swap file. Power loss and SIGKILL bypass shell cleanup.
