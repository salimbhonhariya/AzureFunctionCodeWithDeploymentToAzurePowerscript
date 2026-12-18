# Publishes this project to Azure, then checks that the function responds.
# Uses your Azure login (az login), not the password in the .PublishSettings file.
$app = "hello-function-81410"
$rg = "hello-function-rg"
$function = "greet"   # Update this if you rename the function

Set-Location $PSScriptRoot

az account get-access-token --output none 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "You are not logged in. Run: az login" -ForegroundColor Red
    exit 1
}

func azure functionapp publish $app
if ($LASTEXITCODE -ne 0) {
    Write-Host "Publish failed. See the error above." -ForegroundColor Red
    exit 1
}

Write-Host "Checking the live function..."
$key = az functionapp function keys list --resource-group $rg --name $app --function-name $function --query default -o tsv
for ($i = 1; $i -le 6; $i++) {
    try {
        $reply = Invoke-RestMethod "https://$app.azurewebsites.net/api/${function}?name=Test" -Headers @{ "x-functions-key" = $key } -TimeoutSec 30
        Write-Host "Live: $reply" -ForegroundColor Green
        exit 0
    }
    catch { Start-Sleep -Seconds 5 }
}
Write-Host "Published, but the function did not respond correctly." -ForegroundColor Red
exit 1
