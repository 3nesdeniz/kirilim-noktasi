namespace Kalkan.Api.Endpoints;

/// <summary>Hata gövdesi her yerde {"error": "kod"}; istekteki değerler geri yazılmaz.</summary>
public static class Errors
{
    public static IResult BadRequest(string code) => Of(StatusCodes.Status400BadRequest, code);
    public static IResult Forbidden(string code) => Of(StatusCodes.Status403Forbidden, code);
    public static IResult NotFound(string code) => Of(StatusCodes.Status404NotFound, code);
    public static IResult Conflict(string code) => Of(StatusCodes.Status409Conflict, code);

    private static IResult Of(int status, string code) => Results.Json(new { Error = code }, statusCode: status);
}
