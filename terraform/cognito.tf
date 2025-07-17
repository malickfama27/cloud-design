# # AWS Cognito User Pool : C'est un service qui permet de gérer les utilisateurs et leurs identités dans ton application.
# # Il permet de créer, authentifier et gérer les utilisateurs de manière sécurisée. 
# # Il est souvent utilisé pour gérer les connexions des utilisateurs, les inscriptions et les sessions.
# resource "aws_cognito_user_pool" "cloud_design_user_pool" {
#     name = "${var.cluster_name}-user-pool"
    
#     password_policy {
#         minimum_length = 8
#         require_uppercase = true
#         require_lowercase = true
#         require_numbers = true
#         require_symbols = true
#     }
#     auto_verified_attributes = ["email"]

#     tags = {
#         Name = "${var.cluster_name}-user-pool"
#     }
# } 

# # AWS Cognito User Pool Client : C'est une application qui interagit avec le User Pool pour permettre aux utilisateurs de se connecter, de s'inscrire et de gérer leurs sessions.
# resource "aws_cognito_user_pool_client" "cloud_design_user_pool_client" {
#     name = "${var.cluster_name}-user-pool-client"
#     user_pool_id = aws_cognito_user_pool.cloud_design_user_pool.id
#     generate_secret = true

#     supported_identity_providers = ["COGNITO"]

#     callback_urls = ["https://yourapp.com/callback"]
#     logout_urls = ["https://yourapp.com/logout"]

#     allowed_oauth_flows = ["code"]
#     allowed_oauth_scopes = ["email", "openid"]
#     allowed_oauth_flows_user_pool_client = true

#     explicit_auth_flows = [
#         "ALLOW_USER_PASSWORD_AUTH",
#         "ALLOW_REFRESH_TOKEN_AUTH",
#      ]
# }