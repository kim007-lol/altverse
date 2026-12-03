package reader

import (
	"context"
	"crypto/sha256"
	"errors"
	"fmt"
	"log"
	"math"
	"time"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/r2"
	"aureader/backend/pkg/r2gc"
	"aureader/backend/repositories"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

const proofReplacementCooldown = 10 * time.Second

type proofCooldownError struct{ RetryAfter int }

func (e *proofCooldownError) Error() string {
	return fmt.Sprintf("Bukti baru saja diunggah. Tunggu %d detik sebelum menggantinya.", e.RetryAfter)
}

type proofUploadResult struct {
	OrderID, URL, Key string
	Reused, Replaced  bool
	Report            media.Report
}

func proofMediaSHA(userID, orderID uint64, data []byte) string {
	// Do not expose private proof records to global image/audio SHA dedup.
	return fmt.Sprintf("%x", sha256.Sum256(append([]byte(fmt.Sprintf("topup-proof:%d:%d:", userID, orderID)), data...)))
}

func proofRegistryEntry(key, sha, mime string, size int64, grace time.Time) map[string]any {
	return map[string]any{"r2_key": key, "sha256": sha, "mime_type": mime, "byte_size": size, "width": 0, "height": 0, "ref_count": 0, "status": models.MediaStatusPendingGC, "grace_until": grace, "created_at": time.Now().UTC(), "updated_at": time.Now().UTC()}
}

func queueProofMedia(db *gorm.DB, key, sha, mime string, size int64, grace time.Time) error {
	return db.Table("sys_media_objects").Clauses(clause.OnConflict{Columns: []clause.Column{{Name: "r2_key"}}, DoUpdates: clause.Assignments(map[string]any{"ref_count": 0, "status": models.MediaStatusPendingGC, "grace_until": grace, "updated_at": time.Now().UTC()})}).Create(proofRegistryEntry(key, sha, mime, size, grace)).Error
}

func (h *WalletController) replacePreparedTopUpProof(ctx context.Context, initial *models.TopUp, data []byte, mime string, report media.Report) (proofUploadResult, error) {
	result := proofUploadResult{OrderID: initial.MidtransOrderID, Report: report}
	digest := proofMediaSHA(initial.UserID, initial.ID, data)
	txCtx, cancel := context.WithTimeout(ctx, 12*time.Second)
	defer cancel()
	// Ordinary retries must not create one registry tombstone per request.
	// Finish this locked preflight before staging on the base connection; do not
	// hold a transaction while requesting a second database connection.
	err := h.db.WithContext(txCtx).Transaction(func(tx *gorm.DB) error {
		order, oldKey, reused, err := h.inspectPreparedTopUpProof(txCtx, tx, initial, digest, int64(len(data)))
		if err == nil && reused {
			result.URL, result.Key, result.Reused = *order.PaymentURL, oldKey, true
		}
		return err
	})
	if err != nil || result.Reused {
		return result, err
	}
	key := h.storage.NewKey(fmt.Sprintf("proofs/u%d/o%d", initial.UserID, initial.ID), "payment-proof", mime)
	// Commit the orphan intent BEFORE touching R2. Its grace is longer than the
	// bounded upload transaction, so GC cannot collect an in-flight object.
	if err := queueProofMedia(h.db.WithContext(txCtx), key, digest, mime, int64(len(data)), time.Now().UTC().Add(5*time.Minute)); err != nil {
		return result, errorhandler.NewServiceUnavailable("Bukti belum dapat disimpan. Coba lagi nanti.")
	}
	var oldKey string
	var oldQueued bool
	var putAttempted bool
	err = h.db.WithContext(txCtx).Transaction(func(tx *gorm.DB) error {
		// Another request or an admin may have changed this order after preflight.
		// Recheck under its row lock before any object operation or pointer write.
		order, previousKey, reused, err := h.inspectPreparedTopUpProof(txCtx, tx, initial, digest, int64(len(data)))
		if err != nil {
			return err
		}
		oldKey = previousKey
		if reused {
			result.URL, result.Key, result.Reused = *order.PaymentURL, oldKey, true
			return nil
		}
		objectCtx, stop := context.WithTimeout(txCtx, 8*time.Second)
		defer stop()
		putAttempted = true
		if err := h.storage.Put(objectCtx, key, data, mime); err != nil {
			return errorhandler.NewServiceUnavailable("Bukti belum berhasil diunggah. Coba lagi.")
		}
		head, err := h.storage.Head(objectCtx, key)
		if err != nil || head.Size != int64(len(data)) {
			return errorhandler.NewServiceUnavailable("Bukti belum berhasil diunggah. Coba lagi.")
		}
		url := h.storage.PublicURL(key)
		updated := tx.Model(&models.TopUp{}).Where("id = ? AND user_id = ? AND status = ?", order.ID, initial.UserID, "pending").Update("payment_url", url)
		if updated.Error != nil {
			return updated.Error
		}
		if updated.RowsAffected != 1 {
			return errorhandler.NewConflict("Status pesanan berubah. Muat ulang riwayat pembayaran sebelum mengunggah lagi.")
		}
		active := tx.Model(&models.SysMediaObject{}).Where("r2_key = ?", key).Updates(map[string]any{"status": models.MediaStatusActive, "ref_count": 1, "grace_until": nil})
		if active.Error != nil {
			return active.Error
		}
		if active.RowsAffected != 1 {
			return errors.New("proof staging record unavailable")
		}
		if oldKey != "" {
			referenced, err := r2gc.NewGormInspector(tx, nil).IsKeyStillReferenced(txCtx, oldKey)
			if err != nil {
				return err
			}
			if !referenced {
				if err := queueProofMedia(tx, oldKey, fmt.Sprintf("%x", sha256.Sum256([]byte("proof-gc:"+oldKey))), "application/octet-stream", 0, time.Now().UTC()); err != nil {
					return err
				}
				oldQueued = true
			}
		}
		result.Key = key
		result.URL = url
		result.Replaced = oldKey != ""
		return nil
	})
	if err != nil {
		if putAttempted {
			h.cleanupQueuedProof(context.Background(), key)
		} else {
			h.discardUnwrittenProofStage(key)
		}
		return result, err
	}
	if result.Reused {
		h.discardUnwrittenProofStage(key)
		return result, nil
	}
	if oldQueued {
		h.cleanupQueuedProof(context.Background(), oldKey)
	}
	return result, nil
}

// Both preflight and the pointer transaction use the same current-order checks.
func (h *WalletController) inspectPreparedTopUpProof(ctx context.Context, tx *gorm.DB, initial *models.TopUp, digest string, size int64) (*models.TopUp, string, bool, error) {
	var order models.TopUp
	if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND user_id = ?", initial.ID, initial.UserID).First(&order).Error; err != nil {
		return nil, "", false, errorhandler.NewNotFound("Pesanan pembayaran tidak ditemukan.")
	}
	if order.Status != "pending" {
		return nil, "", false, errorhandler.NewConflict("Pesanan ini sudah diproses. Bukti baru tidak dapat diunggah.")
	}
	oldKey := ""
	if order.PaymentURL != nil {
		oldKey = h.storage.TrustedProofKey(*order.PaymentURL)
	}
	if oldKey != "" {
		previous, err := repositories.NewMediaObjectRepository(tx).FindByKey(ctx, oldKey)
		if err != nil {
			return nil, "", false, err
		}
		if previous != nil && previous.Status == models.MediaStatusActive && previous.SHA256 == digest {
			checkCtx, stop := context.WithTimeout(ctx, 3*time.Second)
			head, headErr := h.storage.Head(checkCtx, oldKey)
			stop()
			if headErr == nil && head.Size == size {
				return &order, oldKey, true, nil
			}
			if headErr != nil && !r2.IsObjectMissing(headErr) {
				return nil, "", false, errorhandler.NewServiceUnavailable("Bukti belum dapat diperiksa. Coba lagi nanti.")
			}
		}
		remaining := time.Until(order.UpdatedAt.Add(proofReplacementCooldown))
		if remaining > 0 {
			return nil, "", false, &proofCooldownError{RetryAfter: int(math.Ceil(remaining.Seconds()))}
		}
	}
	return &order, oldKey, false, nil
}

// A raced retry may have staged before another request attached the same proof.
// No PUT was attempted for this unique key, so remove its unused registry row
// instead of leaving a permanent tombstone. Attempted PUTs retain durable GC.
func (h *WalletController) discardUnwrittenProofStage(key string) {
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	if err := h.db.WithContext(ctx).Where("r2_key = ? AND status = ? AND ref_count = 0", key, models.MediaStatusPendingGC).Delete(&models.SysMediaObject{}).Error; err != nil {
		log.Printf("[proof-cleanup] unwritten stage retry key=%s err=%v", key, err)
	}
}

// The durable queue row is written before this optional immediate attempt.
// Failure or request cancellation leaves pending_gc for the existing worker.
func (h *WalletController) cleanupQueuedProof(ctx context.Context, key string) {
	if h.storage.TrustedProofKey(key) == "" {
		return
	}
	cleanupCtx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	referenced, err := r2gc.NewGormInspector(h.db, nil).IsKeyStillReferenced(cleanupCtx, key)
	if err != nil || referenced {
		return
	}
	if err := h.storage.Delete(cleanupCtx, key); err != nil {
		log.Printf("[proof-cleanup] retry queued key=%s err=%v", key, err)
		return
	}
	if err := repositories.NewMediaObjectRepository(h.db).MarkDeleted(cleanupCtx, key); err != nil {
		log.Printf("[proof-cleanup] deletion marker retry key=%s err=%v", key, err)
	}
}
