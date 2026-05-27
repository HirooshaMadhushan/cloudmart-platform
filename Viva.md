Viva Preparation Plan
The viva is 10–15 minutes, worth 40% of your total mark. Assessors pull directly from §3 and §7 demo checkpoints. Here is every likely question with the exact answer to give, referencing specific files.

Checkpoint 1 — Infrastructure
Q: Walk me through your cluster setup.

We run a managed EKS cluster on AWS in us-east-1 with two t3.medium worker nodes across two availability zones. The control plane is AWS-managed — we don't touch it. Nodes are in private-app subnets and defined in infra/modules/eks/main.tf. We chose t3.medium over t3.small because the 4 GiB of RAM is needed to run 5 services plus sidecar containers without memory pressure — justified in ADR-001.

Q: What is IRSA and why use it instead of an EC2 instance profile?

IRSA — IAM Roles for Service Accounts — binds a Kubernetes ServiceAccount to an AWS IAM role via an OIDC token. Each pod gets its own scoped role. With an instance profile, every pod on the node shares the same permissions. If order-service is compromised with an instance profile, the attacker also has DynamoDB access. With IRSA, order-service only has SQS send/receive — nothing else. Configured in infra/modules/iam/main.tf, annotated on ServiceAccounts across k8s/base/.

Checkpoint 2 — End-to-End Flow
Q: Walk me through a user placing an order.

User hits the React frontend at /orders — traffic enters via ALB + Nginx Ingress. 2. Ingress routes to order-service:8002 over ClusterIP. 3. order-service calls product-service:8001 (internal ClusterIP) to verify stock. 4. order-service publishes an order event to SQS. 5. notification-service polls SQS continuously; when depth > 0, it receives the message, deletes it from the queue, and calls SES to send a confirmation email. 6. KEDA watches the SQS queue depth — if it exceeds 5 messages, it scales up notification-service pods.
Q: How does notification-service connect to SQS without credentials in the pod?

Via IRSA. The pod's ServiceAccount notification-service-sa has an annotation pointing to cloudmart-notification-role, which has IAM policy sqs:ReceiveMessage, sqs:DeleteMessage on the orders queue only, and ses:SendEmail for the verified SES identity. AWS SDK reads the IRSA token from the pod's projected volume, exchanges it for temporary credentials via STS — no secrets stored anywhere. Defined in infra/modules/iam/main.tf.

Checkpoint 3 — Networking
Q: Explain your subnet design.

We use a 3-tier design across 2 AZs — 6 subnets total. Public subnets (/24) hold the NAT Gateways and ALB. Private-app subnets hold EKS worker nodes and application pods. Private-data subnets hold RDS PostgreSQL. Nothing in private subnets is reachable from the internet — only the ALB has an internet-facing IP. Defined in infra/modules/vpc/main.tf.

Q: Why do you have two NAT Gateways in production?

High availability. Each private-app subnet has its own NAT Gateway in the same AZ. If AZ-a's NAT fails, traffic in AZ-b still has egress. In staging we use single_nat_gateway = true to save ~$33/month — acceptable for non-production. Controlled by a Terraform variable.

Q: Why do you use VPC endpoints for DynamoDB and Secrets Manager?

Two reasons: security and cost. With a VPC endpoint, traffic to DynamoDB and Secrets Manager never leaves the AWS network — it goes over the internal backbone, not the public internet. It also eliminates NAT Gateway data-transfer charges for those AWS API calls. DynamoDB uses a Gateway endpoint (free). Secrets Manager uses an Interface endpoint ($0.01/hr). Defined in infra/modules/vpc/main.tf.

Q: How do you know RDS is not accessible from the internet?

RDS is in the private-data subnet, which has no internet gateway route. Its security group (cloudmart-rds-sg) only allows TCP 5432 from the cloudmart-nodes-sg — the EKS worker node security group. An external nc -zv <rds-endpoint> 5432 will hang or be refused because the connection can't even reach the subnet.

Checkpoint 4 — Security
Q: Explain your NetworkPolicy design.

We apply a default-deny ClusterPolicy to cloudmart-prod — all pod-to-pod traffic is blocked unless explicitly allowed. Then we add 6 specific allow policies: allow-product-service, allow-order-service, allow-user-service, allow-notification-service, allow-frontend-egress, and allow-dns. Each allows only the exact ports that the architecture requires. If order-service was compromised, it still couldn't query user-service or DynamoDB directly. All in k8s/base/network-policies/.

Q: What does Kyverno enforce?

Three ClusterPolicies in k8s/security/:

kyverno-block-root.yaml — rejects any Pod that runs as UID 0 or sets allowPrivilegeEscalation: true
kyverno-ecr-only.yaml — rejects images not from *.dkr.ecr.*.amazonaws.com in cloudmart-prod and cloudmart-staging
kyverno-require-limits.yaml — rejects containers without both CPU and memory requests and limits
Q: Why is IMDSv2 important?

The EC2 metadata service (IMDS) at 169.254.169.254 exposes instance credentials, IAM role ARNs, and sensitive data. Without IMDSv2, a server-side request forgery (SSRF) attack from inside a pod can make an HTTP GET to that IP and steal the node's IAM credentials. IMDSv2 requires a PUT first to get a token, then uses that token. We also set hop_limit = 1 in the EKS launch template so the metadata response can't traverse network hops — a container can't reach IMDS even if it tries. Configured in infra/modules/eks/main.tf.

Q: What WAF rules do you run?

Five rules on the ALB-associated WebACL in infra/modules/waf/main.tf:

AWSManagedRulesCommonRuleSet — OWASP Top 10 basics
AWSManagedRulesKnownBadInputsRuleSet — known malicious payloads
AWSManagedRulesSQLiRuleSet — SQL injection
AWSManagedRulesAmazonIpReputationList — known bad IPs, scrapers, botnets
Custom rate-limit rule — 2,000 requests per 5 minutes per IP, blocks DDoS attempts
Checkpoint 5 — CI/CD
Q: Walk me through what happens when you push to develop.

GitHub Actions triggers ci.yml — runs flake8 lint and pytest on Python services, Jest on Node.js services, Trivy CRITICAL scan on each Docker image, and kubeconform manifest validation. 2. If all pass, images are pushed to ECR tagged with the commit SHA. 3. cd-staging.yml triggers — it uses OIDC (no long-lived AWS keys) to assume the GitHub Actions role, runs kubectl set image or ArgoCD sync to update the staging namespace. 4. Waits for kubectl rollout status to confirm pods are healthy. 5. Runs HTTP smoke tests against each service's /health endpoint.
Q: What is OIDC federation and why use it over IAM access keys?

GitHub OIDC lets GitHub Actions prove its identity to AWS by presenting a short-lived token signed by GitHub's OIDC provider. AWS STS exchanges that token for temporary credentials. No static secrets stored in GitHub — nothing to rotate, nothing to leak. Defined via aws_iam_openid_connect_provider in infra/modules/iam/main.tf.

Q: What is a canary deployment and how is it set up for product-service?

Instead of replacing all pods at once, we shift 10% of traffic to the new version first, monitor error rate via a CloudWatch AnalysisTemplate, and only promote to 100% if errors stay below 1%. Configured in k8s/argo-rollouts/ using Argo Rollouts' Rollout resource — replaces the standard Deployment for product-service. If the error rate gate fails, Argo automatically rolls back. Justified in ADR-003.

Q: What does Trivy scan for and what happens on a CRITICAL finding?

Trivy scans the Docker image's OS packages and language dependencies against the CVE database. We set exit-code: "1" and severity: "CRITICAL" in ci.yml — any unfixed critical CVE fails the job immediately, which blocks the push to ECR and prevents deployment. ignore-unfixed: true filters out CVEs with no available patch so the team isn't blocked by non-actionable alerts.

Checkpoint 6 — Autoscaling
Q: How does HPA work for product-service?

HPA reads CPU utilisation from the Metrics Server every 15 seconds. If average CPU across all product-service pods exceeds 60%, it scales up. Min replicas: 2, max: 10. Defined in k8s/base/product-service/hpa.yaml. The target metric is resource.cpu.averageUtilization: 60.

Q: What is KEDA and how is it different from HPA?

HPA scales on CPU/memory — metrics that are internal to the pod. KEDA scales on external event sources. Our notification-service scales to zero replicas when the SQS queue is empty (no orders to process — zero compute cost). When queue depth exceeds 5 messages, KEDA scales up pods. HPA can't scale to zero and can't read SQS depth directly. Configured in k8s/keda/notification-service-scaledobject.yaml using podIdentity: aws — no SQS credentials stored in the ScaledObject, IRSA handles auth.

Checkpoint 7 — Observability
Q: How does distributed tracing work?

The X-Ray daemon runs as a DaemonSet in the xray namespace — one pod per node. Each service SDK (Python aws-xray-sdk, Node.js aws-xray-sdk) instruments HTTP calls and sends UDP segments to the daemon at xray-service.xray:2000. The daemon batches and forwards them to the X-Ray service. In the X-Ray console you see a service map: request → frontend → order-service → product-service, with latency per hop and any errors. DaemonSet in k8s/xray/xray-daemon-daemonset.yaml.

Q: How does the product-service error rate alarm work?

CloudWatch Logs has a metric filter on the product-service log group that increments a custom metric 5xxErrorCount whenever a log line contains an HTTP 5xx status. A CloudWatch Alarm triggers when that metric exceeds 5% over a 5-minute window — calculated as 5xxErrorCount / TotalRequests > 0.05. The alarm sends to an SNS topic which emails madhuraweerasooriye@gmail.com. Defined in infra/modules/monitoring/main.tf.

Q: What is the OrdersPerMinute metric?

It's a CloudWatch log metric filter on the order-service log group. Every time an order is created successfully, order-service logs a JSON line containing "action": "order_created". The filter pattern { $.action = "order_created" } increments the OrdersPerMinute custom metric. This appears on the CloudWatch dashboard and is used to track business throughput — not just infrastructure health. Defined in infra/modules/monitoring/main.tf.

Checkpoint 8 — Cost
Q: What is your monthly cost and cost per 1,000 orders?

Production: approximately $321/month at 10,000 orders/month = $32.10 per 1,000 orders ($0.032 per order). At 5× scale (50K orders/month), fixed costs dominate → ~$6.42/1K orders. Full breakdown in docs/cost-analysis.md.

Q: Would Reserved Instances save money?

Yes. Our two t3.medium nodes cost $61/month on-demand. With 1-year No-Upfront Reserved Instances, the rate drops 37% to $38.54/month — saving $266/year. All-upfront RIs save $297/year but require capital. Savings Plans give ~30% flexibility if we change instance type. We recommend 1-Year No-Upfront. Analysis in docs/cost-analysis.md §4.

Q: Why t3.medium over t3.small or c5.large?

ADR-001 compared three types. t3.small (2 GiB RAM) is insufficient — running 5 services plus daemonsets causes OOMKill under load. c5.large (compute-optimised) costs $0.085/hr vs $0.0416/hr for t3.medium — 2× the cost for a workload that is memory-bound, not compute-bound. t3.medium also provides CPU burst credits for spiky e-commerce traffic without paying for consistently provisioned cores. Detailed in docs/adr/ADR-001-node-instance-type.md.

Checkpoint 9 — Disaster Recovery
Q: What are your RTO and RPO targets and how did you justify them?

Component	RPO	RTO	Why
RDS PostgreSQL	≤5 min	≤2 min	Multi-AZ automatic failover; checkout depends on it
EKS workloads	≤24 hrs	≤30 min	Velero restore; startup dependencies required
DynamoDB	≤5 min	≤5 min	PITR + AWS-managed HA
DNS failover	≤30 sec	≤30 sec	Route 53 health check + S3
Full table in docs/disaster-recovery.md.			
Q: How does Velero backup the cluster?

Velero runs with IRSA — cloudmart-velero-role has S3 put/get/list on cloudmart-velero-<account-id> bucket only. A Schedule resource in k8s/velero/backup-schedule.yaml runs 0 2 * * * (daily at 02:00 UTC), capturing all resources in cloudmart-prod namespace — Deployments, Services, ConfigMaps, Secrets, Ingress. Backups are retained 7 days, stored KMS-encrypted in S3. Restore: velero restore create --from-backup <name> --include-namespaces cloudmart-prod.

Q: What happens if the primary RDS instance fails?

Multi-AZ is enabled in production (rds_multi_az = true in infra/modules/rds/main.tf). AWS maintains a synchronous standby in us-east-1b. On failure, RDS automatically fails over — DNS endpoint updates to point at the standby. The pod connection pool reconnects in under 2 minutes. No manual intervention required. To force for testing: aws rds reboot-db-instance --db-instance-identifier cloudmart-prod --force-failover.

Q: What happens if the ALB goes down?

Route 53 runs an HTTPS health check against /health every 30 seconds. If 3 consecutive checks fail (90-second window), Route 53 automatically switches the DNS record to the failover target — an S3-hosted static maintenance page. CloudFront isn't in scope; the S3 bucket is configured as a website endpoint. Traffic resumes to ALB automatically when health checks pass again. Defined in infra/modules/route53/main.tf.

Likely Trick Questions
Q: Your default-deny NetworkPolicy is on cloudmart-prod. What about cloudmart-staging?

The base manifest is in k8s/base/network-policies/ and applied to both namespaces via Kustomize overlays. Kustomize patches the namespace field for each environment. So staging also has default-deny.

Q: If a Kyverno policy is in enforce mode and it blocks a pod, how do you debug it?

kubectl get policyreport -n cloudmart-prod shows violation details. kubectl describe clusterpolicy <name> shows the rule. During initial deployment, test with validationFailureAction: audit first to log violations without blocking, then switch to enforce.

Q: How do you rotate database credentials without downtime?

Secrets Manager has automatic rotation enabled. When it rotates, External Secrets Operator syncs the new value to the Kubernetes Secret within its refresh interval (1 hour). The user-service pod reads the password at startup from the mounted Secret — a rolling restart via kubectl rollout restart picks up the new credential with zero downtime due to maxUnavailable: 0.

Q: What's the difference between RDS PITR and a Velero backup?

RDS PITR restores the database to any second within the 7-day retention window — it's continuous, AWS-managed, no action required. Velero backs up Kubernetes resources (Deployments, ConfigMaps, Secrets, etc.) — not data. A full DR scenario requires both: Velero to restore the cluster state, RDS PITR to restore data to the correct point in time.

Three ADRs — Key Talking Points
ADR	Decision	Top Alternative Rejected	Why
001	t3.medium	c5.large	2× cost for compute-bound workload; t3 burst credits handle spiky e-commerce load
002	RDS PostgreSQL	DynamoDB	JWT tokens require relational queries (user by email); DynamoDB key-value model forces costly scans
003	Argo Rollouts canary	Blue/Green	Blue/green requires 2× node capacity; canary is gradual with metric gate — lower risk, lower cost
What to prepare for demo day
Create the develop branch now: git checkout -b develop && git push -u origin develop
Add kustomization reference for the new notification-service network policy — check k8s/base/kustomization.yaml includes it
Have these commands memorised — assessor will ask you to type them:
kubectl get nodes
kubectl get pods -n cloudmart-prod
kubectl get networkpolicy -n cloudmart-prod
kubectl get hpa -n cloudmart-prod
velero backup get
kubectl get schedule -n velero
kubectl get scaledobject -n cloudmart-prod
Know your numbers cold: $321/month, $32.10/1K orders, 37% RI saving, 2-minute RTO for RDS, 30-minute RTO for cluster