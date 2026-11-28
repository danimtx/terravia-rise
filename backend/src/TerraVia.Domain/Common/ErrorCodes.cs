namespace TerraVia.Domain.Common;

public static class ErrorCodes
{
    public const string ValidationFailed = "VALIDATION_FAILED";
    public const string AdminKeyInvalid = "ADMIN_KEY_INVALID";
    public const string EvalKeyInvalid = "EVAL_KEY_INVALID";
    public const string CityNotFound = "CITY_NOT_FOUND";
    public const string ItineraryNotFound = "ITINERARY_NOT_FOUND";
    public const string ReservationNotFound = "RESERVATION_NOT_FOUND";
    public const string PlaceNotFound = "PLACE_NOT_FOUND";
    public const string DatabaseUnavailable = "DATABASE_UNAVAILABLE";
    public const string TransitGroupTooLarge = "TRANSIT_GROUP_TOO_LARGE";
    public const string CarGroupTooLarge = "CAR_GROUP_TOO_LARGE";
    public const string BudgetInfeasible = "BUDGET_INFEASIBLE";
    public const string CapacityUnavailable = "CAPACITY_UNAVAILABLE";
    public const string NoCandidates = "NO_CANDIDATES";
    public const string StopNotInItinerary = "STOP_NOT_IN_ITINERARY";
    public const string NoReplacementAvailable = "NO_REPLACEMENT_AVAILABLE";
    public const string CapacityExceeded = "CAPACITY_EXCEEDED";
    public const string ProducerNotLinked = "PRODUCER_NOT_LINKED";
    public const string ReservationsNotAccepted = "RESERVATIONS_NOT_ACCEPTED";
    public const string TransitSuspended = "TRANSIT_SUSPENDED";
    public const string ReservationNotConfirmed = "RESERVATION_NOT_CONFIRMED";
    public const string ReservationAlreadyRated = "RESERVATION_ALREADY_RATED";
    public const string TransportLineNotFound = "TRANSPORT_LINE_NOT_FOUND";
    public const string InternalError = "INTERNAL_ERROR";
}
