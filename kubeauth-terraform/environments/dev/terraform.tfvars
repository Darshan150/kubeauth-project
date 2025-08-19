environment            = "development"
api_server_url         = "http://localhost:3001"
blockchain_url         = "http://127.0.0.1:8545"

# From your running KubeAuth backend logs
contract_address       = "0x7f83DdB7C456958e45d7eFFBaB0DC11e041Ff615"

# From Ganache CLI output (account index 0 - 0x82fdE6... )
blockchain_private_key = "0x83c79c5f6dc84b07dddb098c5e674bef7912ab85d3904f0a73484ee1b3c4b3cc"

jwt_secret             = "dev-jwt-secret-key"
log_level              = "debug"

# Backend and webhook deployment settings
api_replicas           = 1
api_server_image       = "nginx:latest"
webhook_image          = "nginx:latest"

