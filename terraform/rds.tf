# RDS Subnet Group
# À quoi ça sert : Cela définit un groupe de sous-réseaux où vos bases de données seront placées.
# rds_subnet_group : C'est un groupe de "quartiers" (subnets) où les bases de données sont situées.
resource "aws_db_subnet_group" "cloud_design_rds_subnet_group" {
   name =  "${var.cluster_name}-db-subnet-group"
   subnet_ids = aws_subnet.cloud_design_database_subnet[*].id

   tags = {
     name = "${var.cluster_name}-db-subnet-group"
   }
  
}


# RDS Parameter Group
# rds_parameter_group : C'est comme un ensemble de règles pour la base de données,qui définit comment elle doit se comporter.
resource "aws_db_parameter_group" "cloud_design_rds_parameter_group" {
  family = "postgres15"
  name   = "${var.cluster_name}db-parameter-group"

  parameter {
    name  = "log_statement"
    value = "all"
  }

  tags = {
    Name = "${var.cluster_name}-db-parameter-group"
  }
}

locals {
   timestamp = formatdate("YYYYMMDD-HHmmss", timestamp())
}
# Secret Manager for database credentials
# rds_secret : C'est comme un coffre-fort pour stocker les informations sensibles de la base de données, comme le nom d'utilisateur et le mot de passe.
resource "aws_secretsmanager_secret" "cloud_design_rds_secret" {
    for_each =  toset(["inventory", "billing"])
    name = "${var.cluster_name}-${each.value}-db-secret-${local.timestamp}"
    description = "Secret for ${each.value} database credentials"
    recovery_window_in_days = 7
    tags = {
        Name = "${var.cluster_name}-${each.value}-db-secret-${local.timestamp}"
    }
}
# Secrets Manager Secret Version
# secret_version : C'est comme une version spécifique du coffre-fort, qui contient les informations de connexion à la base de données.
# On crée une version du secret pour chaque base de données, contenant le nom d'utilisateur et le mot de passe.
# Chaque version est associée à un secret spécifique, permettant de gérer les informations de connexion de manière sécurisée.Associe chaque secret à son coffre-fort

resource "aws_secretsmanager_secret_version" "cloud_design_rds_secret_version" {
    for_each = toset(["inventory", "billing"])
    secret_id = aws_secretsmanager_secret.cloud_design_rds_secret[each.value].id
    secret_string = jsonencode({
        username = "postgres"
        password = random_password.db_password[each.value].result
    })
}

# Random Password for database credentials
# random_password : C'est comme un générateur de mots de passe aléatoires pour sécuriser les informations de la base de données.
resource "random_password" "db_password" {
    for_each = toset(["inventory", "billing"])
    length = 16
    special = true
    override_special = "!#$%^&*()-_=+[]{}<>?.,"
}

# RDS Instance
# rds_instance : C'est comme une maison pour la base de données, où elle vit et fonctionne.
resource "aws_db_instance" "cloud_design_rds_instance_inventory" {
    identifier = "${var.cluster_name}-inventory-db"
    engine = "postgres"
    engine_version = "15.10"
    instance_class = "db.t3.micro"
    allocated_storage = 20
    storage_type = "gp2"
    storage_encrypted = true

    db_subnet_group_name = aws_db_subnet_group.cloud_design_rds_subnet_group.name
    vpc_security_group_ids = [aws_security_group.rds_sg.id]
    parameter_group_name = aws_db_parameter_group.cloud_design_rds_parameter_group.name

    username = "postgres"
    db_name = "inventory_db"
    password = random_password.db_password["inventory"].result

    backup_retention_period = 7
    backup_window = "03:00-04:00"
    maintenance_window = "sun:04:00-sun:05:00"

    skip_final_snapshot = true
    deletion_protection = false

    tags = {
        Name = "${var.cluster_name}-inventory-db-instance"
    }
}

resource "aws_db_instance" "cloud_design_rds_instance_billing" {
    identifier = "${var.cluster_name}-billing-db"
    engine = "postgres"
    engine_version = "15.10"
    instance_class = "db.t3.micro"
    allocated_storage = 20
    storage_type = "gp2"
    storage_encrypted = true

    db_subnet_group_name = aws_db_subnet_group.cloud_design_rds_subnet_group.name
    vpc_security_group_ids = [aws_security_group.rds_sg.id]
    parameter_group_name = aws_db_parameter_group.cloud_design_rds_parameter_group.name

    username = "postgres"
    db_name = "billing_db"
    password = random_password.db_password["billing"].result

    backup_retention_period = 7
    backup_window = "03:00-04:00"
    maintenance_window = "sun:04:00-sun:05:00"

    skip_final_snapshot = true
    deletion_protection = false

    tags = {
        Name = "${var.cluster_name}-billing-db-instance"
    }
  
}


# # Amazon MQ for RabbitMQ
# # amazon_mq_broker : C'est comme un service de messagerie pour les applications, permettant aux différentes parties de communiquer entre elles.
# resource "aws_mq_broker" "cloud_design_amazon_mq_broker_rabbitmq" {
#     broker_name = "${var.cluster_name}-rabbitmq-broker"
#     engine_type = "RabbitMQ"
#     engine_version = "3.13"
#     host_instance_type = "mq.t3.micro"
#     deployment_mode = "SINGLE_INSTANCE"
#     auto_minor_version_upgrade = true

#     user {
#         username = "admin"
#         password = random_password.rabbitmq_password.result
#     }

#     security_groups = [aws_security_group.cloud_design_rabbitmq_sg.id]
#     subnet_ids = [aws_subnet.cloud_design_private_subnet[0].id]
#     publicly_accessible = false
#     tags = {
#         Name = "${var.cluster_name}-rabbitmq-broker"
#     }

# }
# resource "random_password" "rabbitmq_password" {
#   length  = 16
#   special = true
#   override_special   = "!@#$%^&*()-_+?"
# }

# resource "aws_security_group" "cloud_design_rabbitmq_sg" {
#   name        = "${var.cluster_name}-rabbitmq-sg"
#   description = "Security group for RabbitMQ broker"
#   vpc_id      = aws_vpc.cloud_design_vpc.id

#   ingress {
#     from_port   = 5672
#     to_port     = 5672
#     protocol    = "tcp"
#     security_groups =   [aws_security_group.eks_node_sg.id]
#     }
#   ingress  {
#     from_port   = 15672
#     to_port     = 15672
#     protocol    = "tcp"
#     security_groups = [aws_security_group.eks_node_sg.id]

#   }

#    ingress {
#     from_port   = 5671
#     to_port     = 5671
#     protocol    = "tcp"
#     security_groups =   [aws_security_group.eks_node_sg.id]
    
#     }
#      # AJOUT : Autoriser depuis les subnets privés directement (fallback)
#   ingress {
#     from_port   = 5672
#     to_port     = 5672
#     protocol    = "tcp"
#     cidr_blocks = [
#       "10.0.10.0/24",  # private-subnet-1
#       "10.0.11.0/24"   # private-subnet-2
#     ]
#     description = "AMQP from private subnets (backup rule)"
#   }

#   ingress {
#     from_port   = 5671
#     to_port     = 5671
#     protocol    = "tcp"
#     cidr_blocks = [
#       "10.0.10.0/24",  # private-subnet-1
#       "10.0.11.0/24"   # private-subnet-2
#     ]
#     description = "AMQPS from private subnets (backup rule)"
#   }

#   egress {
#     from_port   = 0
#     to_port     = 0
#     protocol    = "-1"
#     cidr_blocks = ["0.0.0.0/0"]

#     }
#     tags = {
#         Name = "${var.cluster_name}-rabbitmq-sg"
#     }
# }   

resource "aws_security_group" "rds_sg" {
    name = "${var.cluster_name}-rds-sg"
    description = "Security group for RDS database"
    vpc_id = aws_vpc.cloud_design_vpc.id

    ingress {
        from_port = 5432
        to_port = 5432
        protocol = "tcp"
        security_groups = [aws_security_group.eks_node_sg.id]
    }

    # Règle de backup : autoriser depuis les subnets privés
    ingress {
        from_port = 5432
        to_port = 5432
        protocol = "tcp"
        cidr_blocks = [
            "10.0.10.0/24",  # private-subnet-1
            "10.0.11.0/24"   # private-subnet-2
        ]
        description = "PostgreSQL access from EKS private subnets (backup rule)"
    }

    egress {
        from_port = 0
        to_port = 0
        protocol = "-1"
        cidr_blocks = ["0.0.0.0/0"]
    }
    tags = {
        Name = "${var.cluster_name}-rds-sg"
    }
  
}

