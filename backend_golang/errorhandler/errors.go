package errorhandler

import "errors"

// ─── Sentinel errors ────────────────────────────────────────────────────────

var (
	ErrNotFound         = errors.New("resource not found")
	ErrUnauthorized     = errors.New("unauthorized")
	ErrForbidden        = errors.New("forbidden")
	ErrBadRequest       = errors.New("bad request")
	ErrConflict         = errors.New("conflict")
	ErrInternalServer   = errors.New("internal server error")
	ErrValidation       = errors.New("validation failed")
	ErrTokenExpired     = errors.New("token has expired")
	ErrTokenInvalid     = errors.New("token is invalid")
	ErrInsufficientCoin = errors.New("insufficient coins")
	ErrAlreadyExists    = errors.New("already exists")
	ErrPaymentFailed    = errors.New("payment processing failed")
)

// AppError is a structured application error carrying an HTTP status code.
type AppError struct {
	Code      int
	ErrorCode string
	Message   string
	Err       error
	Details   interface{}
}

func (e *AppError) Error() string {
	if e.Err != nil {
		return e.Err.Error()
	}
	return e.Message
}

func (e *AppError) Unwrap() error { return e.Err }

// ─── Constructors ────────────────────────────────────────────────────────────

func NewNotFound(msg string) *AppError {
	return &AppError{Code: 404, Message: msg, Err: ErrNotFound}
}

func NewUnauthorized(msg string) *AppError {
	if msg == "" {
		msg = "Sesi kamu sudah berakhir. Silakan masuk lagi."
	}
	return &AppError{Code: 401, Message: msg, Err: ErrUnauthorized}
}

func NewForbidden(msg string) *AppError {
	if msg == "" {
		msg = "Kamu tidak punya izin untuk melakukan tindakan ini."
	}
	return &AppError{Code: 403, Message: msg, Err: ErrForbidden}
}

func NewBadRequest(msg string) *AppError {
	return &AppError{Code: 400, Message: msg, Err: ErrBadRequest}
}

func NewConflict(msg string) *AppError {
	return &AppError{Code: 409, Message: msg, Err: ErrConflict}
}

func NewInternalError(msg string) *AppError {
	if msg == "" {
		msg = "Internal server error"
	}
	return &AppError{Code: 500, Message: msg, Err: ErrInternalServer}
}

func NewInsufficientCoin() *AppError {
	return &AppError{Code: 402, Message: "Koin kamu tidak cukup untuk tindakan ini.", Err: ErrInsufficientCoin}
}

// NewValidation untuk input yang gagal validasi bentuk (HTTP 422), bukan sekadar
// bad request - klien Flutter membedakan keduanya lewat status code.
func NewValidation(msg string) *AppError {
	if msg == "" {
		msg = "Validation failed"
	}
	return &AppError{Code: 422, Message: msg, Err: ErrValidation}
}

// NewValidationWithDetails returns a 422 AppError carrying structured validation details.
func NewValidationWithDetails(msg string, details interface{}) *AppError {
	err := NewValidation(msg)
	err.Details = details
	return err
}

func NewServiceUnavailable(msg string) *AppError {
	return &AppError{Code: 503, Message: msg, Err: ErrInternalServer}
}
