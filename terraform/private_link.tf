# Front Door creates a private endpoint connection on Microsoft's infrastructure,
# which lands on the storage account as "Pending". Azure has no auto-approve for
# this, so the null_resource polls via az CLI until the connection appears and
# approves it. It can also be approved manually in the portal or with az CLI.
resource "null_resource" "approve_frontdoor_private_link" {
  triggers = {
    origin_id = azurerm_cdn_frontdoor_origin.storage.id
  }

  provisioner "local-exec" {
    command = <<-EOT
      echo "Waiting for Front Door Private Link connection to appear..."
      for i in $(seq 1 18); do
        CONNECTION_ID=$(az network private-endpoint-connection list \
          --id ${azurerm_storage_account.static_site.id} \
          --query "[?properties.privateLinkServiceConnectionState.status=='Pending'].id" \
          --output tsv 2>/dev/null | head -1)

        if [ -n "$CONNECTION_ID" ]; then
          echo "Approving: $CONNECTION_ID"
          az network private-endpoint-connection approve \
            --id "$CONNECTION_ID" \
            --description "Approved by Terraform"
          echo "Done."
          exit 0
        fi

        echo "Not yet (attempt $i/18), retrying in 10s..."
        sleep 10
      done

      echo "ERROR: no pending Private Link connection found after 3 minutes" >&2
      exit 1
    EOT
  }

  depends_on = [azurerm_cdn_frontdoor_origin.storage]
}
