# Kubeadm AWS Platform

A hands-on infrastructure automation project demonstrating how to provision AWS infrastructure, prepare Linux hosts, bootstrap a Kubernetes cluster using `kubeadm`, and deploy containerized applications through Helm and Argo CD.

The project brings together **Terraform, Ansible, Kubernetes, containerd, Helm, Argo CD and GitHub Actions** to build an end-to-end infrastructure and application delivery workflow.

Development is incremental. The initial implementation uses a local VMware Ubuntu Server VM to develop and validate the Ansible host-preparation process before extending it to AWS EC2.

## Objectives

- Provision AWS infrastructure using Terraform.
- Automate Linux host preparation using Ansible.
- Install and configure containerd and Kubernetes components.
- Bootstrap a Kubernetes cluster using kubeadm.
- Deploy a Container Network Interface (CNI).
- Deploy a Node.js application backed by MongoDB.
- Package applications using Helm.
- Implement GitOps-based delivery using Argo CD.
- Orchestrate infrastructure and application delivery using GitHub Actions.
- Document implementation decisions, validation procedures and lessons learned.

## Architecture

The project is organised into five implementation layers.

### 1. Infrastructure provisioning — Terraform

Terraform will manage the AWS infrastructure required by the Kubernetes cluster.

Planned resources:

- VPC, subnets, Internet Gateway and routing.
- Security Groups with restricted access to required ports.
- IAM roles and policies.
- EC2 instances for one control-plane node and two worker nodes.

Infrastructure will be defined using reusable variables, outputs and modular configuration.

### 2. Host configuration — Ansible

Ansible prepares Linux hosts for Kubernetes installation through focused playbooks and reusable roles.

| Playbook | Responsibility |
|---|---|
| `01-host-preparation.yml` | Validate host compatibility and install common packages |
| `02-swap.yml` | Disable active swap and persist the configuration |
| `03-kernel.yml` | Load and persist required kernel modules |
| `04-networking.yml` | Configure and apply Kubernetes networking parameters |
| `05-container-runtime.yml` | Install containerd, configure the systemd cgroup driver and install crictl |
| `06-kubernetes-packages.yml` | Install and hold kubeadm, kubelet and kubectl versions |
| `07-validation.yml` | Validate host, kernel, networking, runtime and Kubernetes package readiness |

The automation uses reusable roles:

- `common`
- `swap`
- `kernel`
- `networking`
- `containerd`
- `crictl`
- `kubernetes`
- `validation`

Playbooks are independently executable and designed to be idempotent. Repeated execution should not introduce unnecessary changes once the host reaches its intended configuration.

### 3. Kubernetes bootstrap — kubeadm

The initial cluster bootstrap will be performed manually to understand the Kubernetes initialization process.

Planned activities:

- Initialize the control plane using `kubeadm init`.
- Configure kubectl access.
- Install the selected CNI plugin.
- Join worker nodes using `kubeadm join`.
- Validate node registration and cluster health.
- Inspect control-plane components and underlying Linux services.

Cluster bootstrap and worker joining may subsequently be automated using Ansible.

### 4. Application delivery — Helm and Argo CD

A Node.js application using Express and MongoDB will demonstrate containerization and GitOps-based deployment.

The intended delivery process:

1. Develop and build the application.
2. Build and publish the container image to Amazon ECR.
3. Package the Kubernetes deployment configuration as a Helm chart.
4. Store application and deployment configuration in Git.
5. Configure Argo CD to monitor the repository.
6. Deploy and reconcile the application through GitOps.

### 5. Workflow orchestration — GitHub Actions

GitHub Actions will eventually orchestrate infrastructure provisioning, host configuration and application delivery.

The initial implementation will use manually triggered workflows (`workflow_dispatch`).

The intended workflow:

1. Authenticate with AWS.
2. Initialise and validate Terraform.
3. Provision AWS infrastructure.
4. Configure the provisioned hosts using Ansible.
5. Bootstrap and configure Kubernetes.
6. Deploy the application.

AWS authentication will use GitHub Actions OIDC federation with IAM rather than long-lived AWS access keys stored as repository secrets.

Workflows will incorporate least-privilege permissions, approval controls where appropriate, Terraform remote-state protection and safeguards against unintended resource creation or costs.

---

## Prerequisites

The following tools are required across the development and deployment workflow.

| Tool | Purpose |
|---|---|
| Git | Source control and repository management |
| Bash | Shell scripting and automation |
| OpenSSH | Secure access to remote Linux hosts |
| Terraform CLI | AWS infrastructure provisioning |
| AWS CLI | AWS authentication and resource management |
| Python 3 | Ansible runtime |
| Ansible Core | Linux host configuration |
| Docker Engine | Application container image builds |
| kubectl | Kubernetes cluster administration |

Terraform, AWS CLI, Docker and Ansible are required for their respective implementation stages; not every tool is needed to execute the current local Ansible playbooks.

### Install Terraform CLI

Install Terraform using the official HashiCorp installation instructions for your operating system:

https://developer.hashicorp.com/terraform/install

Verify the installation:

```bash
terraform version
```

### Install AWS CLI

Follow the official AWS CLI installation instructions:

https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html

Verify:

```bash
aws --version
```

AWS authentication and configuration will be introduced when implementing the Terraform AWS infrastructure.

### Install Ansible Core

Ansible is executed from a Linux control environment. This project currently uses WSL2.

Install Python and Ansible Core:

```bash
sudo apt update
sudo apt install -y python3 python3-pip python3-venv
```

A Python virtual environment is recommended to keep the Ansible installation isolated:

```bash
python3 -m venv ~/.venvs/kubeadm-aws-platform

source ~/.venvs/kubeadm-aws-platform/bin/activate

pip install ansible-core
```

Verify:

```bash
ansible --version
```

The project was initially developed and tested with Ansible Core 2.21.5 and Python 3.12.3.

### Install Docker

Docker Engine will be used for building the Node.js application image.

Follow the official installation instructions:

https://docs.docker.com/engine/install/

Verify:

```bash
docker --version
```

Docker is not required for the current Kubernetes host-preparation playbooks. Containerd is installed separately on the managed Kubernetes nodes.

---

## Remote Linux Host Access

Ansible connects to managed Linux hosts over SSH. Before executing privileged playbooks, configure SSH authentication and privilege escalation.

### 1. Generate an SSH key pair

On the Ansible control machine:

```bash
ssh-keygen -t ed25519 -C "kubeadm-aws-platform"
```

Use a passphrase where appropriate.

This generates:

- Private key: `~/.ssh/id_ed25519`
- Public key: `~/.ssh/id_ed25519.pub`

**Never commit the private key to Git.**

### 2. Configure the managed host

For a local Ubuntu VM, copy the public key to the remote user:

```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub ben@192.168.92.130
```

For AWS EC2, the public key will be supplied through the Terraform-managed EC2 key-pair configuration. The private key remains on the control machine.

Ensure the remote user has the required sudo privileges.

### 3. Test SSH connectivity

```bash
ssh ben@192.168.92.130
```

Then test Ansible connectivity:

```bash
ansible k8s_nodes -m ping
```

Test privilege escalation:

```bash
ansible k8s_nodes -m ping -b -K
```

The `-K` option prompts for the become password rather than storing it in the repository.

---

## Repository Structure

The repository evolves as implementation progresses. The current Ansible structure and intended future layout are shown below.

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
│   ├── ansible.cfg
│   ├── inventory/
│   │   ├── lab.yml
│   │   └── group_vars/
│   │       └── k8s_nodes.yml
│   ├── playbooks/
│   │   ├── 01-host-preparation.yml
│   │   ├── 02-swap.yml
│   │   ├── 03-kernel.yml
│   │   ├── 04-networking.yml
│   │   ├── 05-container-runtime.yml
│   │   ├── 06-kubernetes-packages.yml
│   │   └── 07-validation.yml
│   └── roles/
│       ├── common/
│       ├── swap/
│       ├── kernel/
│       ├── networking/
│       ├── containerd/
│       ├── crictl/
│       ├── kubernetes/
│       └── validation/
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

The Terraform, Kubernetes and application directories represent the intended structure and will be populated as their implementation begins.

---

## Ansible Configuration and Execution

### Select the project configuration

From the `ansible/` directory:

```bash
export ANSIBLE_CONFIG="$PWD/ansible.cfg"
```

This explicitly selects the project's Ansible configuration.

It is necessary in the current WSL development environment because Ansible may ignore automatic configuration-file discovery when the repository resides on a world-writable Windows-mounted filesystem.

The project configuration defines the inventory location and role search path.

### Inspect inventory

```bash
ansible-inventory --graph

ansible-inventory --host cka-control-plane
```

### Execute playbooks

Syntax-check a playbook before execution:

```bash
ansible-playbook --syntax-check playbooks/05-container-runtime.yml
```

Execute it:

```bash
ansible-playbook playbooks/05-container-runtime.yml -K
```

The same approach applies to the other playbooks.

### Validate the node

Run the complete pre-bootstrap validation:

```bash
ansible-playbook --syntax-check playbooks/07-validation.yml

ansible-playbook playbooks/07-validation.yml -K
```

The validation role checks:

- Operating system, architecture, CPU and memory.
- Active swap devices.
- Required kernel modules.
- Kubernetes networking parameters.
- containerd service state and enablement.
- Systemd cgroup driver configuration.
- CRI runtime readiness.
- Kubernetes component versions and package holds.

The validation playbook is read-only. It verifies the resulting system state without attempting to repair or modify it.

---

## Local Development Environment

### Ansible control machine

The initial control environment:

| Component | Configuration |
|---|---|
| Operating system | Windows 11 Pro with WSL2 |
| Python | 3.12.3 |
| Ansible Core | 2.21.5 |
| Version control | Git |

### Managed node

The initial managed node is an Ubuntu Server VM running on VMware Workstation.

| Component | Configuration |
|---|---|
| Operating system | Ubuntu Server 26.04.1 LTS |
| Kernel | 7.0.0-48-generic |
| Architecture | x86_64 |
| CPU | 2 vCPUs |
| Memory | Approximately 3.3 GiB |
| Container runtime | containerd 2.2.2 |
| Kubernetes packages | 1.37.4 |
| CRI tools | crictl 1.37.0 |

The local lab currently contains one control-plane VM. The target AWS environment will extend this to one control-plane and two worker nodes.

### Implementation decisions

**Inventory and privilege escalation**

Host-specific connection details are kept in the inventory rather than embedded in reusable roles.

The local Ubuntu 26.04 VM uses `sudo-rs`. During initial Ansible execution, normal sudo invocation resulted in privilege-escalation prompt timeouts.

The local inventory therefore defines:

```yaml
ansible_become_exe: /usr/bin/sudo.ws
```

This is deliberately host-specific. Future AWS Ubuntu instances are expected to use the standard sudo executable, so the local workaround is not configured globally.

**Swap configuration**

The swap role checks active swap devices, disables them and persists the change in `/etc/fstab`.

During development, a regular expression initially matched already-commented swap entries. The expression was refined to distinguish active entries from commented ones, ensuring repeated execution does not continue modifying the file.

**Container runtime**

Containerd is configured to use the systemd cgroup driver, aligning its cgroup management with the systemd-based Linux host.

The `crictl` role installs a versioned CRI diagnostic utility and configures its runtime and image endpoints to use the containerd socket.

**Idempotency**

Playbooks are executed repeatedly to verify that the desired state has been reached.

A successful second execution should report `changed=0` when no further configuration changes are required.

---

## Design Principles

- **Infrastructure as Code:** Terraform manages AWS infrastructure.
- **Configuration as Code:** Ansible manages Linux host configuration.
- **Modularity:** Reusable roles and focused playbooks separate responsibilities.
- **Idempotency:** Repeated configuration runs converge on the intended state.
- **Separation of concerns:** Configuration logic remains independent of workflow orchestration.
- **Security:** Private keys, credentials, kubeconfigs and other sensitive material are excluded from source control.
- **Reproducibility:** Provisioning, validation and teardown procedures are documented.
- **Incremental delivery:** Each implementation milestone is tested and committed independently.

## Implementation Roadmap

| Phase | Scope | Status |
|---|---|---|
| 1 | Linux host preparation and compatibility checks | Implemented and locally validated |
| 2 | Swap, kernel and networking configuration | Implemented and locally validated |
| 3 | Containerd and crictl installation/configuration | Implemented and locally validated |
| 4 | Kubernetes package installation and version management | Implemented and locally validated |
| 5 | Node readiness validation | Implemented and locally validated |
| 6 | Manual kubeadm control-plane initialization | Next |
| 7 | CNI installation and worker-node joining | Planned |
| 8 | Terraform AWS infrastructure provisioning | Planned |
| 9 | Ansible configuration against AWS EC2 | Planned |
| 10 | Node.js application and Helm chart | Planned |
| 11 | Argo CD GitOps integration | Planned |
| 12 | GitHub Actions orchestration | Planned |
| 13 | End-to-end validation, documentation and teardown | Planned |

## Security and Cost Considerations

- Use IAM roles and least-privilege permissions.
- Use GitHub OIDC federation instead of long-lived AWS access keys.
- Restrict SSH and Kubernetes API access to trusted sources.
- Never commit private keys, credentials, tokens or kubeconfigs.
- Protect Terraform remote state and restrict access.
- Use approval gates for infrastructure-changing workflows where appropriate.
- Monitor AWS resource usage and costs.
- Destroy lab infrastructure when it is no longer required.

## Project Status

This is an evolving hands-on infrastructure and platform engineering project.

The initial implementation has established a repeatable Ansible-based process for preparing and validating a Linux host for Kubernetes.

The next milestone is manual Kubernetes control-plane initialization using kubeadm, followed by CNI deployment and worker-node registration.

Terraform, AWS provisioning, application delivery and GitHub Actions orchestration will be introduced incrementally as the underlying components are implemented and validated.

Architecture decisions, implementation details, validation results and lessons learned will be maintained alongside the code.