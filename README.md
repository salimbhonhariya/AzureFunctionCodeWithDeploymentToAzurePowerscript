# Azure Function with a PowerShell deploy script

A small C# Azure Function that returns a greeting. You can publish it to Azure in two ways:

- **Automatically:** every push to `main` deploys it through GitHub Actions.
- **By hand:** a PowerShell script publishes it in one step and checks that it works.

```
GET /api/greet?name=Salim
→ Hello, Salim! ...
```

If `name` is missing, the function returns `400 Bad Request` with a hint.

## Tech stack

- C# on .NET 11, using the Azure Functions isolated worker model
- An HTTP trigger with `AuthorizationLevel.Function`, so calls in Azure need a function key
- The Azure Functions Flex Consumption hosting plan
- PowerShell and the Azure CLI for deployment

## Project files

| File | Purpose |
|---|---|
| `HelloFunction.cs` | The `greet` function |
| `Program.cs` | Starts the Functions host |
| `host.json` | Functions host settings |
| `deploy.ps1` | Publishes the app to Azure and checks that it responds |
| `.vscode/tasks.json` | Includes a **Deploy to Azure** task that runs `deploy.ps1` |
| `.github/workflows/deploy.yml` | Deploys to Azure on every push to `main` |

## Prerequisites

- [.NET 11 SDK](https://dotnet.microsoft.com/download)
- [Azure Functions Core Tools v4](https://learn.microsoft.com/azure/azure-functions/functions-run-local)
- [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli), only for deploying
- PowerShell 7 (`pwsh`), only for deploying

## Run it locally

1. Create `local.settings.json` in the project folder. It isn't in the repository because it can hold secrets.

   ```json
   {
     "IsEncrypted": false,
     "Values": {
       "AzureWebJobsStorage": "",
       "FUNCTIONS_WORKER_RUNTIME": "dotnet-isolated"
     }
   }
   ```

2. Start the app:

   ```powershell
   dotnet run
   ```

3. Open http://localhost:7071/api/greet?name=Salim

   You don't need a key on your own machine.

   After changing code, press `Ctrl+C` and run `dotnet run` again. If you don't stop the running copy first, the build fails with a "file is locked" error.

## Deploy to Azure

### 1. Create the Azure resources (once)

```powershell
az login

$id = Get-Random -Minimum 10000 -Maximum 99999
$rg = "hello-function-rg"
$location = "eastus"
$storage = "hellostore$id"
$app = "hello-function-$id"

az group create --name $rg --location $location
az storage account create --name $storage --location $location --resource-group $rg --sku Standard_LRS --allow-blob-public-access false
az functionapp create --resource-group $rg --name $app --storage-account $storage --flexconsumption-location $location --runtime dotnet-isolated --runtime-version 11
```

To check that .NET 11 is available in your region, run:

```powershell
az functionapp list-flexconsumption-runtimes --location eastus --runtime dotnet-isolated --query "[].version" -o tsv
```

### 2. Point the script at your app

Edit the variables at the top of `deploy.ps1`:

```powershell
$app = "hello-function-81410"   # your function app name
$rg = "hello-function-rg"       # your resource group
$function = "greet"             # the name in [Function("...")]
```

### 3. Publish

```powershell
pwsh -ExecutionPolicy Bypass -File .\deploy.ps1
```

You can also run it from VS Code: press `Ctrl+Shift+P`, choose **Tasks: Run Task**, then **Deploy to Azure**.

The script does the following:

1. Checks that you're logged in with `az login`.
2. Publishes the code with `func azure functionapp publish`.
3. Gets the function key and calls the live function.
4. Prints `Live: ...` in green if it works, or an error in red if it doesn't.

It uses your Azure CLI login, so it doesn't need a publish profile or password.

## Deploy automatically with GitHub Actions

Every push to `main` builds the app and deploys it to Azure, using [`.github/workflows/deploy.yml`](.github/workflows/deploy.yml). Each run appears in the repository's **Actions** tab, and a green tick means the new code is live.

A push that changes only `README.md` doesn't deploy, because nothing in the app has changed.

To start a deployment without pushing, open the **Actions** tab, choose **Deploy to Azure Functions**, then **Run workflow**.

Test your changes locally first, because every code change you push to `main` goes live.

### How the workflow signs in

The workflow signs in to Azure with OpenID Connect: GitHub gets a short-lived token for each run, so no password or publish profile is stored in GitHub.

- Azure has a user-assigned managed identity that trusts pushes to `main` in this repository only.
- That identity has the **Website Contributor** role on the function app only.
- GitHub stores the identity's IDs as repository variables, not secrets: `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_SUBSCRIPTION_ID`.

### Set it up for your own copy

If you fork or copy this repository, connect it to your own function app.

1. Set `AZURE_FUNCTIONAPP_NAME` in [`.github/workflows/deploy.yml`](.github/workflows/deploy.yml) to your app name.

2. Create the identity and allow it to deploy:

   ```powershell
   $rg = "hello-function-rg"
   $app = "YOUR_APP_NAME"
   $idName = "github-deploy-hello-function"

   az identity create --resource-group $rg --name $idName
   $principalId = az identity show --resource-group $rg --name $idName --query principalId -o tsv
   $appId = az functionapp show --resource-group $rg --name $app --query id -o tsv
   az role assignment create --assignee-object-id $principalId --assignee-principal-type ServicePrincipal --role "Website Contributor" --scope $appId
   ```

3. Trust pushes to `main` from your repository. GitHub identifies a repository with its numeric owner and repository IDs, so get those first:

   ```powershell
   $repo = "YOUR_GITHUB_USER/YOUR_REPO"
   $ownerId = gh api "repos/$repo" --jq ".owner.id"
   $repoId = gh api "repos/$repo" --jq ".id"
   $owner, $name = $repo.Split("/")

   az identity federated-credential create --resource-group $rg --identity-name $idName --name github-main-push `
     --issuer https://token.actions.githubusercontent.com `
     --subject "repo:$owner@$ownerId/$name@${repoId}:ref:refs/heads/main" `
     --audiences api://AzureADTokenExchange
   ```

   If the **Sign in to Azure** step fails with `AADSTS700213`, the error message shows the subject GitHub sent. Use that exact text as `--subject`.

4. Save the IDs in GitHub:

   ```powershell
   gh variable set AZURE_CLIENT_ID --repo $repo --body (az identity show --resource-group $rg --name $idName --query clientId -o tsv)
   gh variable set AZURE_TENANT_ID --repo $repo --body (az account show --query tenantId -o tsv)
   gh variable set AZURE_SUBSCRIPTION_ID --repo $repo --body (az account show --query id -o tsv)
   ```

5. Push to `main`, or run the workflow from the **Actions** tab.

## Call the deployed function

Send the function key in the `x-functions-key` header:

```powershell
$key = az functionapp function keys list --resource-group hello-function-rg --name YOUR_APP_NAME --function-name greet --query default -o tsv
Invoke-RestMethod "https://YOUR_APP_NAME.azurewebsites.net/api/greet?name=Salim" -Headers @{ "x-functions-key" = $key }
```

In a browser, put the key in the URL instead:

```
https://YOUR_APP_NAME.azurewebsites.net/api/greet?name=Salim&code=YOUR_KEY
```

If you get a `401` error, the key is missing or wrong.

## Keep secrets out of the repository

`.gitignore` excludes these files. Don't commit them:

- `local.settings.json`
- `*.PublishSettings`, which contains a deployment password

Don't put function keys in code or in this README either.

## Clean up

To delete every Azure resource in this resource group:

```powershell
az group delete --name hello-function-rg
```
