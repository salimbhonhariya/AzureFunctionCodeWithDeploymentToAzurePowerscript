using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Logging;

namespace HelloFunctionApp;

public class HelloFunction(ILogger<HelloFunction> logger)
{
    // The name in [Function] becomes the URL: /api/greet
    // AuthorizationLevel.Function means callers need a key once this runs in Azure.
    [Function("greet")]
    public IActionResult Run(
        [HttpTrigger(AuthorizationLevel.Function, "get")] HttpRequest req)
    {
        // Reads ?name=... from the URL
        string? name = req.Query["name"];

        logger.LogInformation("Hello function was called.");

        if (string.IsNullOrWhiteSpace(name))
        {
            return new BadRequestObjectResult("Please add ?name=YourName to the URL.");
        }

        return new OkObjectResult($"Hello, {name}! Once again , just changed to new version..Your Azure Function is working.");
    }
}
