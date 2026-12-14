# To do: deploy paper requests from the website

Visitors to the OTTER website can now ask otterbot to read a paper. On the upload
page, "From a Paper" takes a DOI, arXiv id or ADS / journal link. An admin
approves or declines the request in the "Paper requests" section of `/vetting`,
and a new `otterbot requests` CronJob processes the approved ones. Results land
in the vetting collection, like the weekly run's. The visitor follows progress on
`/paper-request/<arXiv id>`.

Requests are stored in the `otterbot_ledger` collection, which the weekly run
already uses. otter-web and otterbot both read and write it as the vetting user.

This chart change only adds the CronJob. The code is on these branches:

| Repo | Branch | Merge into |
| --- | --- | --- |
| otter-web | `add-data-with-otterbot` | `main` |
| otterbot | `pipeline_user_web_requests` | `pipeline` |
| otter-docker | `otterbot-requests-cronjob` (this PR) | `main` |

## Steps

1. **Merge the otter-web and otterbot branches, then deploy both together.**
   - An older otterbot doesn't know the request statuses (`requested`,
     `request_declined`, `request_approved`). Its weekly run would skip any paper
     a visitor requested.
   - The website image clones otter-web's `main` when it is built (see
     `Dockerfile`). It needs a rebuild after the merge, with
     `otterImage.tag` updated.

2. **Build a new otterbot image** and set `otterbot.image.tag`. `v0.1.0` has
   no `requests` command, so the requests job would fail with that image.

3. **Add the `otterbot.requests` section to the real `values.yaml`.** Copy it
   from `values-template.yaml`:

   ```yaml
   otterbot:
     requests:
       enabled: true
       schedule: "0 */4 * * 0,2-6"  # every 4 hours, except Mondays
       activeDeadlineSeconds: 14400
   ```

   Without it the chart creates only the weekly `otterbot` CronJob, as before.
   The schedule skips Mondays so it doesn't run alongside the weekly job
   (`0 6 * * 1`). If the weekly schedule moves to another day, change this one
   too. Both use the cluster's time zone.

4. **Check that `secret.ads_api_key` is set.** The website now uses it to look
   up each requested paper in ADS (`ADS_DEV_KEY` in `deploy-otterweb.yaml`).
   Nothing else needs adding: the requests job uses the weekly job's secrets.

5. **Check the chart renders both CronJobs.** Nobody has run `helm template`
   on this change yet:

   ```bash
   helm template otter otter-helm-chart -f otter-helm-chart/values-template.yaml \
     --set otterbot.enabled=true | grep -A3 "kind: CronJob"
   ```

   You should see `otterbot` and `otterbot-requests`.

6. **Test end to end, on minikube first.**
   - On `/upload`, choose "From a Paper" and submit an arXiv id, e.g.
     `2001.01409`. The page moves to `/paper-request/2001.01409`, showing
     "Pending review".
   - On `/vetting`, approve it under "Paper requests".
   - Run the job instead of waiting up to 4 hours:
     `kubectl create job --from=cronjob/otterbot-requests otterbot-requests-manual`.
   - The status page should end at "In vetting" (documents in the vetting
     collection), "Declined" (out of scope, or no machine-readable data) or
     "Failed". A failure's error and traceback are in the paper's
     `otterbot_ledger` entry.
   - With no approved requests, the job prints `{"requests": 0}` and exits
     without calling Claude.

## Good to know

- **Each request runs once.** A request that fails, including one that runs out
  of the token budget, stays failed and is not retried.
- **Repeat requests are not processed again.** Submitting a paper that is
  already requested, or that otterbot has already handled, shows its existing
  status page.
- **There is no email yet.** The plan is to email visitors when their request's
  status changes. It needs SMTP access, which is still to be arranged.
