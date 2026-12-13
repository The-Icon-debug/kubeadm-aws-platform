# Kubeadm AWS Platform

A hands-on infrastructure automation project demonstrating how to provision AWS infrastructure, prepare Linux hosts, bootstrap a Kubernetes cluster using `kubeadm`, and deploy containerized applications through GitOps with ArgoCD and Helm.

The project brings together **Terraform, Ansible, Kubernetes, Helm and ArgoCD** to demonstrate an end-to-end infrastructure and application delivery workflow.

## Objectives

- Provision AWS infrastructure using Terraform.
- Automate Linux host preparation and Kubernetes prerequisites using Ansible.
- Install and configure containerd as the Kubernetes container runtime.
- Install and configure Kubernetes components: kubeadm, kubelet and kubectl.
- Bootstrap a Kubernetes cluster using kubeadm.
- Deploy and configure a Container Network Interface (CNI).
- Package a Node.js application using Helm.
- Implement GitOps-based application delivery using ArgoCD.
- Document the architecture, implementation decisions and operational procedures.

## Architecture

The project follows four main implementation layers.

### 1. Infrastructure Provisioning — Terraform

Terraform provisions the underlying AWS infrastructure.

Planned resources:

- VPC and networking components.
- Public and private subnets, as appropriate.
- Internet Gateway and routing.
- Security Groups with restricted access to required ports.
- IAM roles and policies.
- EC2 instances for Kubernetes control-plane and worker nodes.

Infrastructure configuration will be managed as code, with reusable variables and outputs.

### 2. Host Configuration — Ansible

Ansible prepares the provisioned Linux hosts for Kubernetes installation.

Host preparation includes:

- System and hostname configuration.
- Swap configuration and persistent disablement.
- Required kernel modules, including `overlay` and `br_netfilter`.
- Persistent kernel module loading.
- Kernel networking parameters using sysctl.
- IP forwarding and bridge netfilter configuration.
- Required system packages and dependencies.

Container runtime configuration includes:

- Installing containerd.
- Configuring the containerd CRI plugin.
- Configuring the systemd cgroup driver.
- Enabling and validating the containerd system service.

Kubernetes package installation includes:

- Configuring the official Kubernetes package repository.
- Installing kubeadm, kubelet and kubectl.
- Managing package versions and preventing unintended upgrades.
- Validating package installation and service configuration.

Ansible automation will be organised into small, focused playbooks and reusable roles. Tasks will be designed to be idempotent so that repeated executions do not introduce unnecessary changes.

### 3. Kubernetes Bootstrap — kubeadm

The initial cluster bootstrap will be performed manually to reinforce understanding of the Kubernetes control-plane and node registration processes.

Planned activities:

- Initialize the control plane using `kubeadm init`.
- Configure kubectl access.
- Install the selected CNI plugin.
- Join worker nodes using `kubeadm join`.
- Validate node registration and cluster health.
- Inspect Kubernetes control-plane components and node services.

Automating cluster initialization and worker-node joining may be introduced in a later iteration using Ansible.

### 4. Application Delivery — Helm and ArgoCD

A simple Node.js web application will be used to demonstrate containerization and GitOps-based application delivery.

The planned workflow:

1. Build the Node.js application.
2. Package it into a container image.
3. Publish the image to Amazon Elastic Container Registry (ECR).
4. Create a Helm chart for the application.
5. Store the chart and deployment configuration in Git.
6. Configure ArgoCD to monitor the repository.
7. Deploy and reconcile the application through ArgoCD.

Kubernetes resources will include the appropriate Deployments, Services and ingress configuration.

## Repository Structure

The repository will evolve as implementation progresses. The proposed structure is:

```text
kubeadm-aws-platform/
│
├── README.md
│
├── terraform/
│   ├── providers.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── main.tf
│   ├── networking.tf
│   ├── security-groups.tf
│   ├── iam.tf
│   └── ec2.tf
│
├── ansible/
│   ├── inventory/
│   ├── group_vars/
│   ├── playbooks/
│   └── roles/
│       ├── common/
│       ├── kernel/
│       ├── networking/
│       ├── containerd/
│       └── kubernetes/
│
├── kubernetes/
│   ├── bootstrap/
│   ├── networking/
│   └── argocd/
│
└── applications/
    └── nodejs-app/
        ├── src/
        ├── Dockerfile
        └── helm/
            └── nodejs-app/
                ├── Chart.yaml
                ├── values.yaml
                └── templates/
```

## Design Principles

- **Infrastructure as Code:** AWS infrastructure will be provisioned and managed through Terraform.
- **Configuration as Code:** Ansible will manage host configuration and package installation.
- **Modularity:** Terraform modules, Ansible roles and focused playbooks will separate responsibilities.
- **Idempotency:** Repeated Ansible executions should converge hosts to the intended configuration.
- **Version Control:** Infrastructure, automation and application deployment configuration will be maintained in Git.
- **Security:** Credentials, private keys, kubeconfigs and other sensitive material will not be committed to the repository.
- **Reproducibility:** The implementation will include deployment, validation and teardown procedures.

## Implementation Roadmap

| Phase | Scope | Status |
|---|---|---|
| 1 | Linux host preparation and Kubernetes compatibility checks | In progress |
| 2 | Containerd installation and configuration | In progress |
| 3 | Kubernetes package installation | Planned |
| 4 | Terraform AWS infrastructure provisioning | Planned |
| 5 | Ansible host preparation automation | Planned |
| 6 | kubeadm control-plane initialization and worker joining | Planned |
| 7 | CNI installation and cluster validation | Planned |
| 8 | Node.js container image and Helm chart | Planned |
| 9 | ArgoCD GitOps integration | Planned |
| 10 | Documentation and end-to-end validation | Planned |

## Development Environment

Initial implementation and validation will be performed on an Ubuntu Server virtual machine using VMware Workstation.

The validated local environment will serve as the reference for developing and testing the Ansible host preparation and Kubernetes installation automation before applying it to AWS EC2 instances.

The AWS environment will provide the final infrastructure deployment target.

## Security and Cost Considerations

- Use IAM roles and least-privilege policies wherever possible.
- Restrict SSH and Kubernetes API access to trusted sources.
- Avoid storing credentials and secrets in Git.
- Use a remote Terraform state backend with appropriate access controls.
- Monitor AWS resource usage and costs.
- Destroy lab infrastructure when it is no longer required.

## Project Status

This is an evolving hands-on project accompanying Kubernetes certification preparation and broader DevOps and platform engineering development.

Implementation details, architecture decisions, validation results and lessons learned will be documented as the project progresses.
