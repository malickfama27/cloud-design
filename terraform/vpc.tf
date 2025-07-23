# VPC Configuration
# VPC (Virtual Private Cloud)
# VPC : C'est comme créer un "terrain" virtuel où tu vas construire ton infrastructure.
resource "aws_vpc" "cloud_design_vpc" {
    cidr_block = var.vpc_cidr
    enable_dns_support = true
    enable_dns_hostnames = true

    tags = {
        Name = "${var.cluster_name}-vpc"
    }
  
}

# Internet Gateway
# Internet Gateway : C'est comme une porte d'entrée pour que ton terrain puisse communiquer avec l'extérieur (Internet).
# Il permet aux ressources dans ton VPC d'accéder à Internet et vice versa.
resource "aws_internet_gateway" "cloud_design_igw" {
    vpc_id = aws_vpc.cloud_design_vpc.id

    tags = {
        Name = "${var.cluster_name}-igw"
    }
  
}

# Subnet public
# Subnet : C'est un "quartier" dans ton terrain (VPC) où les machines sont accessibles depuis Internet.
# Subnet : C'est comme diviser ton terrain en différentes zones. Ici, on crée un "subnet" public où les ressources peuvent être accessibles depuis Internet.
# On utilise le CIDR block pour définir la plage d'adresses IP de ce subnet.
# Le subnet public est celui qui est accessible depuis l'Internet, contrairement au subnet privé qui est isolé.

resource "aws_subnet" "cloud_design_public_subnet" {
    count = 2
    vpc_id =  aws_vpc.cloud_design_vpc.id
    cidr_block = "10.0.${count.index + 1}.0/24" 
    availability_zone = data.aws_availability_zones.available.names[count.index]
    map_public_ip_on_launch = true

    tags = {
        Name = "${var.cluster_name}-public-subnet-${count.index + 1}"
        "kubernetes.io/role/elb" = "1"  # Tag for Kubernetes ELB
    }
  
}

# Data sources
data "aws_availability_zones" "available" {
  state = "available"
}
# Private Subnet
# Private Subnet : C'est un "quartier" dans ton terrain (VPC) où les machines ne sont pas accessibles depuis Internet.
# On crée un "subnet" privé où les ressources ne sont pas directement accessibles depuis Internet
resource "aws_subnet" "cloud_design_private_subnet" {
    count = 2
    vpc_id = aws_vpc.cloud_design_vpc.id
    cidr_block = "10.0.${count.index + 10}.0/24"
    availability_zone = data.aws_availability_zones.available.names[count.index]

    tags = {
        Name = "${var.cluster_name}-private-subnet-${count.index + 1}"
        "kubernetes.io/role/internal-elb" = "1"  # Tag for Kubernetes Internal ELB
    }
}

#Database Subnet
# Database Subnet : C'est un "quartier" dans ton terrain (VPC) où les bases de données sont situées.
# On crée un "subnet" pour les bases de données, qui est isolé des autres ressources pour des raisons de sécurité.
resource "aws_subnet" "cloud_design_database_subnet" {
    count = 2
    vpc_id = aws_vpc.cloud_design_vpc.id
    cidr_block = "10.0.${count.index + 20}.0/24"
    availability_zone = data.aws_availability_zones.available.names[count.index]

    tags = {
        Name = "${var.cluster_name}-database-subnet-${count.index + 1}"
    }
}

# Nat Gateway
# Nat Gateway : C'est comme un "routeur" qui permet aux ressources dans le subnet privé d'accéder à Internet sans être directement accessibles depuis l'extérieur.
#EIP (Elastic IP) : C'est une adresse IP statique qui peut être associée à une ressource dans AWS, comme un NAT Gateway.
# On crée deux EIPs pour les NAT Gateways, qui seront utilisés pour permettre aux ressources dans les subnets privés d'accéder à Internet.
resource "aws_eip" "cloud_design_nat_eip" {
   count = 2
   domain = "vpc"
    tags = {
         Name = "${var.cluster_name}-nat-eip-${count.index + 1}"
    }
}

resource "aws_nat_gateway" "cloud_design_nat_gateway" {
    count = 2
    allocation_id = aws_eip.cloud_design_nat_eip[count.index].id
    subnet_id = aws_subnet.cloud_design_public_subnet[count.index].id

    tags = {
        Name = "${var.cluster_name}-nat-gateway-${count.index + 1}"
    }
  
    depends_on = [ aws_internet_gateway.cloud_design_igw ]
}

# Route Table 
# Route Table : C'est comme un plan de circulation qui indique comment les données peuvent circuler dans ton terrain (VPC).
# On crée une table de routage pour le subnet public, qui permet aux ressources dans ce subnet d'accéder à Internet via l'Internet Gateway.
resource "aws_route_table" "cloud_design_public_route_table" {
    vpc_id = aws_vpc.cloud_design_vpc.id
    route {
        cidr_block = "0.0.0.0/0"
        gateway_id = aws_internet_gateway.cloud_design_igw.id
    }
    tags = {
        Name = "${var.cluster_name}-public-route-table"
    }
}

resource "aws_route_table" "cloud_design_private_route_table" {
    count = 2
    vpc_id = aws_vpc.cloud_design_vpc.id
    route  {
        cidr_block = "0.0.0.0/0"
        nat_gateway_id = aws_nat_gateway.cloud_design_nat_gateway[count.index].id
    }   
    tags = {
        Name = "${var.cluster_name}-private-route-table-${count.index + 1}"
    }
  
}

resource "aws_route_table" "cloud_design_database_route_table" {

    vpc_id = aws_vpc.cloud_design_vpc.id
    
    route {
        cidr_block = "0.0.0.0/0"
        nat_gateway_id = aws_nat_gateway.cloud_design_nat_gateway[0].id
    }
    
    tags = {
      Name = "${var.cluster_name}-database-route-table"
    }
  
}

# Route Table Association
# Route Table Association : C'est comme attribuer un plan de circulation à un quartier spécifique.  
resource "aws_route_table_association" "cloud_design_public_route_table_association" {
    count = 2
    subnet_id = aws_subnet.cloud_design_public_subnet[count.index].id
    route_table_id = aws_route_table.cloud_design_public_route_table.id
  
}

resource "aws_route_table_association" "cloud_design_private_route_table_association" {
    count = 2
    subnet_id = aws_subnet.cloud_design_private_subnet[count.index].id
    route_table_id =  aws_route_table.cloud_design_private_route_table[count.index].id
  
}

resource "aws_route_table_association" "cloud_design_database_route_table_association" {
    count = 2
    subnet_id = aws_subnet.cloud_design_database_subnet[count.index].id
    route_table_id = aws_route_table.cloud_design_database_route_table.id
  
}