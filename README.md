# Cloud Photo Gallery

CSE 415 - Fundamentals of Cloud Computing

## 1. Project Overview

Cloud Photo Gallery is a web application where users can sign in,
upload photos and view their personal galleries.

The application uses Azure for hosting and authentication, and AWS
for photo storage, database operations and event-driven processing.

Live application:
https://cloud-photo-gallery-c9ab6ffbd5.azurewebsites.net/

## 2. Architecture

```mermaid
flowchart TD
    U[User Browser]
    E[Microsoft Entra ID]
    GA[Google Analytics 4]

    subgraph Azure
        APP[App Service - Frontend and Flask API]
        KV[Key Vault]
        APP -->|Managed Identity| KV
    end

    subgraph AWS
        S3[Private S3 Bucket]
        DB[DynamoDB]
        L[Lambda]
        S3 -->|Object created event| L
        L -->|Update photo status| DB
    end

    U <-->|Sign in| E
    U <-->|HTTPS| APP
    APP -->|Token validation| E
    APP <--> S3
    APP <--> DB
    U -->|upload_photo| GA

    GH[GitHub Actions]
    GH -->|OIDC| APP
    GH -->|OIDC| L
```

When a user uploads a photo, the backend creates a record in
DynamoDB with PENDING status and stores the photo in S3.
The S3 upload event triggers Lambda, which changes the status
to READY.

## 3. Cloud Services

| Service | Why it was used |
|---------|-----------------|
| Azure App Service | Hosts the frontend and Flask API without managing a server. |
| Microsoft Entra ID | Provides user authentication. |
| Azure Key Vault | Stores AWS credentials securely. |
| Azure Managed Identity | Allows the backend to access Key Vault. |
| Amazon S3 | Provides private photo storage. |
| Amazon DynamoDB | Stores photo metadata and status. |
| AWS Lambda | Handles photo upload events. |
| AWS IAM | Manages access permissions. |
| Amazon CloudWatch | Stores Lambda logs. |
| Google Analytics 4 | Tracks the custom upload_photo event. |

The backend validates access tokens and restricts photo access
to the authenticated user. The S3 bucket is private.

## 4. Deployment and CI/CD

The infrastructure is managed using Terraform.

- infra/bootstrap: Terraform state bucket
- infra/aws: AWS resources
- infra/identity: Entra ID applications
- infra/azure: Azure resources

Required tools: Python 3.12, Terraform, AWS CLI, Azure CLI and Git.

Clone the repository:

```bash
git clone https://github.com/ceyda-demir/cloud-photo-gallery.git
cd cloud-photo-gallery
```

Sign in to AWS and Azure using their CLI tools.

Apply the bootstrap configuration first to create the state bucket.
Then initialize and apply the AWS, identity and Azure configurations
in that order.

```bash
terraform init -backend-config="bucket=YOUR_STATE_BUCKET"
terraform plan
terraform apply
```

The bootstrap configuration uses local state.
The other configurations use an encrypted S3 remote backend
with state locking.

Account-specific variables, application IDs, redirect URLs and OIDC
subjects must be configured for the target environment.

The AWS backend access key and its Key Vault secret were created
manually to keep credentials out of Terraform state.
Budget alerts, GitHub repository variables and the GA4 property
were also configured manually.

GitHub Actions runs code checks, Terraform validation and AWS/Azure
Terraform plans on authorized internal pull requests.
The plans run with refresh disabled.

After a merge into main, the deployment workflow updates AWS Lambda
and Azure App Service using OIDC. Infrastructure changes are applied
separately through Terraform.

Both CI and CD workflows were tested successfully.

## 5. Cost Analysis

The monthly estimate is based on a small demo workload
of up to 100 photos, limited requests and the Azure Free F1 plan.

| Provider | Estimated monthly cost | Actual cost |
|----------|------------------------|-------------|
| AWS | < $1.00 | ## 5. Cost Analysis

Azure App Service uses the Free F1 plan.
DynamoDB uses on-demand capacity, and Lambda runs only when needed.
Budget alerts were configured before creating project resources.

| Provider | Estimated cost | Actual cost |
|----------|----------------|-------------|
| AWS | Pending | Pending |
| Azure | Pending | Pending |

Billing screenshots will be added here.

Cloud resources will be removed after the demonstration.
The Terraform state bucket will be removed last.

.00 |
| Azure | < $1.00 | < ## 5. Cost Analysis

Azure App Service uses the Free F1 plan.
DynamoDB uses on-demand capacity, and Lambda runs only when needed.
Budget alerts were configured before creating project resources.

| Provider | Estimated cost | Actual cost |
|----------|----------------|-------------|
| AWS | Pending | Pending |
| Azure | Pending | Pending |

Billing screenshots will be added here.

Cloud resources will be removed after the demonstration.
The Terraform state bucket will be removed last.

.01 |
| Total | < $2.00 | < ## 5. Cost Analysis

Azure App Service uses the Free F1 plan.
DynamoDB uses on-demand capacity, and Lambda runs only when needed.
Budget alerts were configured before creating project resources.

| Provider | Estimated cost | Actual cost |
|----------|----------------|-------------|
| AWS | Pending | Pending |
| Azure | Pending | Pending |

Billing screenshots will be added here.

Cloud resources will be removed after the demonstration.
The Terraform state bucket will be removed last.

.01 |

The actual costs were checked on December 13, 2026.
Billing data may be delayed.

Monthly budget alerts of $5 were configured on both providers.

### AWS Cost Explorer

![AWS cost](docs/aws-cost.png)

### Azure Cost Analysis

![Azure cost](docs/azure-cost.png)

Cloud resources will be removed after the demonstration.
The Terraform state bucket will be removed last.

## 6. Individual Contribution

Ceyda Demir

- Cloud setup and configuration
- Frontend design and application integration
- Terraform and CI/CD configuration
- Deployment, troubleshooting and testing
- Project documentation

AI tools were used to assist with development and troubleshooting.

## 7. Demo Video

[Watch the project demo on YouTube](https://youtu.be/BvgC2EJTtpE)


