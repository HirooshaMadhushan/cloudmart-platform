You are a senior AWS cloud architect, DevOps engineer, Kubernetes platform engineer, and security engineer.

I need you to implement a complete production-grade solution for the following university cloud infrastructure assignment on AWS. The system is called “CloudMart”, a microservices-based e-commerce platform that must run on AWS managed Kubernetes and follow industry-style production, security, observability, cost, and disaster recovery practices.

Your task is to give me a COMPLETE, PRACTICAL, STEP-BY-STEP IMPLEMENTATION for AWS, with actual technical decisions, exact AWS services, architecture, Terraform structure, Kubernetes manifests/Helm structure, IAM design, CI/CD workflows, monitoring setup, DR strategy, and commands. Do not stay at theory level. I want implementation-ready output.

Important instructions for your response:
1. Use AWS services only.
2. Map all generic services in the assignment to exact AWS services.
3. Make decisions suitable for a student project with low cost, but still production-grade enough to satisfy the assignment.
4. Whenever there are multiple valid options, choose the best AWS option and explain briefly why.
5. Give me the final answer in a well-structured way with headings, tables, code blocks, directory structures, and checklists.
6. I want implementation artifacts, not just explanations.
7. Where useful, generate starter code/config examples.
8. Assume I want both staging and production environments.
9. Keep the design aligned with the assignment exactly. Do not remove required components.
10. If something is too expensive or too complex for a student group, propose the cheapest acceptable AWS alternative and clearly mention the tradeoff.

Here is the CloudMart system context you must implement:

MICROSERVICES:
- product-service: Python/Flask, port 8001
  Responsibilities: product catalogue CRUD, search, category management, image URL references stored in managed NoSQL DB
- order-service: Node.js/Express, port 8002
  Responsibilities: create/read/update orders, emit order events to managed message queue, read product availability from product-service
- user-service: Python/Flask, port 8003
  Responsibilities: registration, login (JWT), profile management, passwords hashed with bcrypt, data in managed PostgreSQL
- notification-service: Node.js, port 8004
  Responsibilities: consumes order events from queue, sends email notifications, no inbound HTTP traffic
- frontend: React/Nginx, port 80/443
  Responsibilities: SPA served by Nginx, calls backend through Ingress/load balancer, SSL termination at load balancer

INTER-SERVICE COMMUNICATION:
- frontend -> product-service, order-service, user-service via Ingress / ALB
- order-service -> product-service via internal ClusterIP
- order-service -> managed message queue
- notification-service -> message queue and email service only, no inbound HTTP
- user-service -> PostgreSQL on port 5432
- product-service -> NoSQL database via private connectivity if possible

REQUIRED AWS SERVICES TO USE:
- Managed Kubernetes: Amazon EKS
- Container Registry: Amazon ECR
- Managed Relational DB: Amazon RDS for PostgreSQL
- Managed NoSQL DB: Amazon DynamoDB
- Managed Message Queue: Amazon SQS
- Email Service: Amazon SES
- Load Balancer / Ingress: AWS Load Balancer Controller with ALB
- Monitoring/Logs: Amazon CloudWatch + Container Insights
- Threat Detection: Amazon GuardDuty
- Object Storage: Amazon S3
- KMS: AWS KMS
- Secret Management: AWS Secrets Manager
- IAM / Workload Identity: IAM Roles for Service Accounts (IRSA)
- DNS: Route 53
- WAF: AWS WAF
- VPC Endpoints where recommended
- VPC Flow Logs where useful
- CloudTrail if relevant
- Optional tracing: AWS X-Ray

MANDATORY ASSIGNMENT REQUIREMENTS TO SATISFY:
A. Networking
- VPC with large CIDR, spanning at least 2 AZs
- Three-tier subnet design: public, private app, private data
- IGW, NAT gateway, route tables
- Security groups for ALB, EKS nodes, DB, bastion
- Least privilege justification
- Prefer private connectivity for DynamoDB and Secrets Manager
- Optionally enable VPC Flow Logs

B. Containerisation
- Dockerfile for each service
- Multi-stage builds where applicable
- Non-root USER
- Minimal base images
- HEALTHCHECK
- Push to ECR
- Lifecycle rule keeping only last 10 images
- .dockerignore per service
- Optional Docker Compose for local development
- Vulnerability scanning with Trivy in CI

C. Kubernetes on EKS
- All 5 services as Deployments
- 2 replicas minimum for product, order, user, frontend
- Resource requests and limits
- Liveness/readiness probes
- Rolling update strategy with maxSurge=1 maxUnavailable=0
- ClusterIP for backend services
- Ingress for frontend/backend routes using AWS ALB Ingress Controller
- Namespaces: cloudmart-staging and cloudmart-prod
- ConfigMaps for non-sensitive config
- Secrets injected from AWS Secrets Manager using External Secrets Operator or Secrets Store CSI Driver
- HPA for product-service and order-service at 60% CPU
- Recommended PDB
- Recommended cluster autoscaler
- Distinction: KEDA for notification-service scaling on SQS queue depth

D. Security
- Default deny NetworkPolicy in prod namespace
- Explicit allow NetworkPolicies for only allowed traffic
- IRSA with separate IAM role per service:
  * product-service -> DynamoDB access only
  * order-service -> SQS send/receive only as needed
  * notification-service -> SQS receive/delete + SES send only
  * user-service -> read DB credentials from Secrets Manager only
- Node role must not have admin permissions
- Encryption at rest and in transit
- IMDSv2 hardened
- GuardDuty enabled
- WAF attached to ALB
- Optional Kyverno or OPA Gatekeeper policies to block root/privileged containers and enforce ECR-only images

E. CI/CD
- Branching strategy: main, develop, feature/*
- CI on push to main and develop:
  * lint + unit tests
  * build Docker images
  * push to ECR with commit SHA tags
  * Trivy scan, fail on CRITICAL
  * kubeconform or kubeval validation
- CD:
  * develop -> staging
  * main -> prod
- Rolling deployment
- Optional manual approval before prod
- Optional smoke tests
- Distinction: canary for product-service using Argo Rollouts or Flagger

F. Observability
- Container Insights enabled
- Logs for all services to CloudWatch Logs
- Dashboard showing CPU, memory, request rate, error rate, queue depth, DB connections
- Alarm: product-service error rate > 5% for 5 min
- Optional custom metric: orders per minute
- Distinction: distributed tracing with X-Ray

G. Infrastructure as Code
- ALL infrastructure provisioned with Terraform
- Remote state in S3 with locking via DynamoDB
- Variables for staging/prod
- Optional Helm for Kubernetes apps
- Distinction: GitOps with ArgoCD

H. Cost Management
- Tag all resources:
  Project=cloudmart
  Environment=(prod|staging)
  Team=(group-id)
  Owner=(email)
- AWS Budgets alert
- Cost reporting by tags
- ADR for node type selection with cost/performance tradeoff
- Optional unit economics: infrastructure cost per 1000 orders

I. Disaster Recovery
- Define RTO and RPO
- RDS automated backups with 7-day retention and point-in-time restore
- Kubernetes resources backed up to Git and optionally Velero
- Optional multi-AZ RDS
- Distinction: Route 53 failover to static error page in S3

WHAT I WANT FROM YOU:
Please generate the following sections in order:

1. AWS Architecture Overview
- Final AWS architecture summary
- AWS service mapping table
- Short rationale for why AWS design meets the assignment

2. High-Level Implementation Strategy
- Recommended order of implementation for a student team
- Milestones from initial setup to final demo

3. Production-Grade AWS Network Design
- VPC CIDR
- Exact subnet layout across 2 AZs
- Public/private-app/private-data subnets
- NAT placement
- Route table design
- Security group design
- Bastion host decision
- VPC endpoints for DynamoDB and Secrets Manager
- Show this as a text diagram and subnet table

4. Terraform Project Structure
- Give a recommended folder structure for /infra
- Separate modules for vpc, eks, ecr, rds, dynamodb, sqs, ses, iam, monitoring, budgets, security
- Show backend configuration for S3 + DynamoDB locking
- Show environment structure for staging/prod
- Mention key Terraform resources to use in each module

5. EKS Cluster Design
- Managed node groups vs Fargate decision
- Recommended instance type for low cost
- Replica strategy
- Namespaces
- Add-ons required:
  * AWS Load Balancer Controller
  * Metrics Server
  * Cluster Autoscaler
  * External Secrets Operator or Secrets Store CSI Driver
  * KEDA
  * optional ArgoCD / Argo Rollouts / Kyverno
- Explain why each is included

6. IAM and IRSA Design
- Exact IAM roles needed
- Which Kubernetes service account maps to which IAM role
- Least privilege policy examples for:
  * product-service DynamoDB access
  * order-service SQS
  * notification-service SQS + SES
  * user-service Secrets Manager
- Node IAM role responsibilities only
- Mention IMDSv2 hardening

7. Data Layer Design
- RDS PostgreSQL setup for user-service
- DynamoDB table design for product-service
- SQS queue design for order events
- SES sandbox/test setup for notification-service
- Encryption settings
- Secrets storage approach

8. Containerisation Standards
- Provide best-practice Dockerfile templates for:
  * Python Flask service
  * Node.js service
  * React + Nginx frontend
- Include HEALTHCHECK, non-root, slim images, multi-stage where useful
- Give example .dockerignore
- Give Docker Compose idea for local development

9. Kubernetes Manifests / Helm Design
- Recommended /k8s folder structure
- Base + overlays or Helm chart approach
- For each service, show which resources are needed:
  * Deployment
  * Service
  * ConfigMap
  * Secret reference
  * ServiceAccount
  * HPA
  * PDB
- Show example Kubernetes YAML for at least one backend service and one frontend Ingress
- Include rolling update strategy, probes, requests/limits

10. Ingress and Routing Design
- How to expose frontend through ALB
- Path-based routing if needed
- TLS termination
- ACM certificate usage
- Route 53 DNS record setup
- WAF placement

11. NetworkPolicy Design
- Default deny policy
- Explicit allow rules for:
  * Ingress to product/order/user from frontend path only
  * order-service to product-service
  * notification-service no inbound
  * DNS egress if needed
- Show sample YAML policies

12. CI/CD Implementation on GitHub Actions
- Recommended branch strategy
- Workflow structure for CI and CD
- Separate workflows or reusable workflow design
- Steps:
  * lint/test
  * build
  * Trivy scan
  * push to ECR
  * validate manifests
  * deploy to EKS
  * smoke test
- Provide example GitHub Actions YAML structure
- Mention how to store AWS credentials securely
- Mention OIDC federation from GitHub to AWS if possible

13. Observability and Alerting
- CloudWatch Container Insights setup
- Log groups per service
- Dashboard widgets to include
- Alarm for product-service error rate > 5% over 5 minutes
- How to collect application metrics
- Optional X-Ray tracing path

14. Security Hardening Checklist
- Cluster hardening
- Image scanning
- Secrets handling
- WAF
- GuardDuty
- CloudTrail
- KMS encryption
- Non-root containers
- Restrict privileged pods
- Kyverno policies
- Least privilege SGs
- Private DB
- Explain how to demonstrate these in the live demo

15. Cost Optimisation Plan
- Low-cost AWS choices that still satisfy requirements
- Which resources are most expensive
- How to keep within student budget
- Tags and AWS Budgets setup
- Cost per 1000 orders estimation approach
- ADR suggestion for node instance selection

16. Disaster Recovery Plan
- Recommended RTO and RPO
- RDS backup and PITR
- Velero or Git-backed manifest backup
- Restore process
- Optional Route 53 failover to static S3 error page
- What to show in the demo

17. Architecture Decision Records
- Draft 3 ADRs in Michael Nygard format:
  * ADR-001 Kubernetes node instance type selection
  * ADR-002 Database technology for user-service
  * ADR-003 Deployment strategy for product-service

18. Final GitHub Repository Structure
- Show complete recommended repository tree:
  /infra
  /k8s
  /services
  /.github/workflows
  /docs/adr
  README.md

19. Demo Mapping
- Map each assignment demo checkpoint to exactly what commands, AWS console pages, and evidence screenshots should be shown

20. Final Implementation Roadmap
- Give me a practical sequence:
  Week 1, Week 2, Week 3, Week 4
- Mention team task split suggestions

Very important output rules:
- Be concrete and implementation-oriented.
- Use AWS service names exactly.
- Use realistic defaults.
- Prefer the cheapest acceptable design where possible.
- Include code snippets and YAML/Terraform examples where helpful.
- Highlight mandatory vs recommended vs distinction items clearly.
- Do not leave gaps like “you can decide later.” Make the decisions for me unless absolutely necessary.
- If a feature is too advanced for initial implementation, mark it as Phase 2 after core completion.
- End with a final “minimum viable pass version” and a “distinction-enhanced version”.

Now produce the complete AWS implementation guide.