# Les identifiants viennent de l'environnement : profil local, ou OIDC en CI. Jamais dans le code.
provider "aws" {
  region = "eu-west-3"
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_id" {
  type = string
}

variable "alb_security_group_id" {
  type        = string
  description = "Security group du load balancer, seule source autorisée"
}

variable "image_ref" {
  type        = string
  description = "Image signée, référencée par son empreinte (ghcr.io/<compte>/cantine@sha256:...)"
}

resource "aws_security_group" "web" {
  name        = "cantine-web"
  description = "Instance Cantine, joignable seulement par le load balancer"
  vpc_id      = var.vpc_id

  # Plus de SSH : l'administration passe par SSM Session Manager
  ingress {
    description     = "HTTP depuis le load balancer"
    from_port       = 5000
    to_port         = 5000
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  egress {
    description = "HTTPS sortant (registre, API AWS)"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_iam_role" "web" {
  name = "cantine-web"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Moindre privilège : lire et écrire dans son bucket, lire son secret. Rien d'autre.
data "aws_iam_policy_document" "web" {
  statement {
    sid       = "MenusBucket"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${aws_s3_bucket.menus.arn}/*"]
  }

  statement {
    sid       = "PaymentSecret"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.payment.arn]
  }

  # Le bucket et le secret sont chiffrés par notre clé KMS : sans ces droits, l'instance ne lit rien
  statement {
    sid       = "CantineKms"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.cantine.arn]
  }
}

resource "aws_iam_role_policy" "web" {
  name   = "cantine-web"
  role   = aws_iam_role.web.id
  policy = data.aws_iam_policy_document.web.json
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.web.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "web" {
  name = "cantine-web"
  role = aws_iam_role.web.name
}

data "aws_caller_identity" "courant" {}

resource "aws_kms_key" "cantine" {
  description         = "Chiffrement du bucket et du secret de Cantine"
  enable_key_rotation = true
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AdministrationParLeCompte"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.courant.account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })
}

resource "aws_secretsmanager_secret" "payment" {
  #checkov:skip=CKV2_AWS_57:clé fournie par le prestataire de paiement, rotation manuelle trimestrielle ; revue au 01/03/2027
  name       = "cantine/payment-api-key"
  kms_key_id = aws_kms_key.cantine.arn
  # La valeur est saisie hors de Terraform, pour ne pas finir dans le state.
}

resource "aws_instance" "web" {
  ami                    = "ami-0123456789abcdef0"
  instance_type          = "t3.micro"
  subnet_id              = var.private_subnet_id
  vpc_security_group_ids = [aws_security_group.web.id]
  iam_instance_profile   = aws_iam_instance_profile.web.name
  monitoring             = true
  ebs_optimized          = true

  # IMDSv2 obligatoire, et une limite de saut à 1 : un conteneur n'atteint plus les métadonnées
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted = true
  }

  # Le secret est lu au démarrage par l'hôte, dans Secrets Manager : il n'est plus dans le code
  user_data = <<-EOF
    #!/bin/bash
    SECRET=$(aws secretsmanager get-secret-value --secret-id cantine/payment-api-key --query SecretString --output text)
    docker run -d -p 5000:5000 -e PAYMENT_API_KEY="$SECRET" ${var.image_ref}
  EOF
}

resource "aws_s3_bucket" "menus" {
  # Exceptions acceptées pour ce projet école, chacune justifiée et datée :
  #checkov:skip=CKV_AWS_18:pas de compte de journalisation centralisée dans ce projet école ; revue au 01/03/2027
  #checkov:skip=CKV_AWS_144:menus non critiques, pas de réplication dans une autre région ; revue au 01/03/2027
  #checkov:skip=CKV2_AWS_62:aucun traitement déclenché par les dépôts de fichiers ; revue au 01/03/2027
  #checkov:skip=CKV2_AWS_61:le versionnement suffit, pas de règle de cycle de vie ; revue au 01/03/2027
  bucket = "cantine-menus-esgi"
}

resource "aws_s3_bucket_public_access_block" "menus" {
  bucket                  = aws_s3_bucket.menus.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "menus" {
  bucket = aws_s3_bucket.menus.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "menus" {
  bucket = aws_s3_bucket.menus.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.cantine.arn
    }
  }
}
