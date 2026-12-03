package services

import (
	"errors"
	"testing"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"
)

type fakeUnlockRepo struct {
	repositories.EpisodeUnlockRepository
	unlockedMap map[string]bool
	coins       map[uint64]int
}

func (f *fakeUnlockRepo) IsUnlocked(userID, episodeID uint64) (bool, error) {
	key := string(rune(userID)) + ":" + string(rune(episodeID))
	return f.unlockedMap[key], nil
}

func (f *fakeUnlockRepo) Unlock(userID, episodeID, _ uint64, authorID uint64, priceCoins int) error {
	key := string(rune(userID)) + ":" + string(rune(episodeID))
	if f.unlockedMap[key] {
		return repositories.ErrAlreadyUnlocked
	}
	if f.coins[userID] < priceCoins {
		return repositories.ErrInsufficientCoins
	}
	f.coins[userID] -= priceCoins
	f.coins[authorID] += priceCoins
	f.unlockedMap[key] = true
	return nil
}

type fakeUnlockEpRepo struct {
	repositories.EpisodeRepository
	priceCoins int
	status     string
}

func (f *fakeUnlockEpRepo) FindByID(id uint64) (*models.Episode, error) {
	if id == 404 {
		return nil, errors.New("not found")
	}
	price := f.priceCoins
	if price == 0 {
		price = 10
	}
	if id == 999 {
		price = 0 // Free
	}
	status := f.status
	if status == "" {
		status = "published"
	}
	return &models.Episode{
		ID:         id,
		SeriesID:   1,
		Title:      "Episode Test",
		PriceCoins: price,
		Status:     status,
	}, nil
}

type fakeUnlockSeriesRepo struct {
	repositories.SeriesRepository
	status string
}

func (f *fakeUnlockSeriesRepo) FindByID(id uint64) (*models.Series, error) {
	status := f.status
	if status == "" {
		status = "ongoing"
	}
	return &models.Series{
		ID:       id,
		AuthorID: 42,
		Status:   status,
	}, nil
}

func TestUnlockRequiresAnAvailableEpisodeAndSeries(t *testing.T) {
	for _, tc := range []struct{ episode, series string }{
		{"draft", "ongoing"},
		{"scheduled", "ongoing"},
		{"published", "draft"},
	} {
		t.Run(tc.episode+"/"+tc.series, func(t *testing.T) {
			coins := map[uint64]int{7: 50, 42: 100}
			payments := &fakeUnlockRepo{unlockedMap: make(map[string]bool), coins: coins}
			svc := NewUnlockService(payments, &fakeUnlockEpRepo{status: tc.episode}, &fakeUnlockSeriesRepo{status: tc.series}, &fakeUnlockUserRepo{coins: coins}, nil, nil)
			if result, err := svc.Unlock(7, 100); result != nil || !errors.Is(err, errorhandler.ErrNotFound) {
				t.Fatalf("unavailable purchase: result=%+v err=%v", result, err)
			}
			if coins[7] != 50 || coins[42] != 100 || len(payments.unlockedMap) != 0 {
				t.Fatal("blocked purchase changed wallet or access")
			}
		})
	}
}

type fakeUnlockUserRepo struct {
	repositories.UserRepository
	coins map[uint64]int
}

func (f *fakeUnlockUserRepo) FindByID(id uint64) (*models.User, error) {
	return &models.User{
		ID:    id,
		Coins: f.coins[id],
	}, nil
}

// This exercises the service with an in-memory repository, not database concurrency.
func TestFifteenCoinEpisodePurchasedTwiceDebitsOnce(t *testing.T) {
	coins := map[uint64]int{7: 30, 42: 0}
	repo := &fakeUnlockRepo{unlockedMap: make(map[string]bool), coins: coins}
	svc := NewUnlockService(repo, &fakeUnlockEpRepo{priceCoins: 15}, &fakeUnlockSeriesRepo{}, &fakeUnlockUserRepo{coins: coins}, nil, nil)
	first, err := svc.Unlock(7, 100)
	if err != nil {
		t.Fatal(err)
	}
	if first.CoinsSpent != 15 || first.CoinsRemaining != 15 || coins[7] != 15 {
		t.Fatalf("first purchase: result=%+v balance=%d", first, coins[7])
	}
	second, err := svc.Unlock(7, 100)
	if !errors.Is(err, errorhandler.ErrConflict) || second != nil {
		t.Fatalf("duplicate must conflict: result=%+v err=%v", second, err)
	}
	if coins[7] != 15 || len(repo.unlockedMap) != 1 {
		t.Fatalf("duplicate purchase altered balance/access: balance=%d unlocks=%d", coins[7], len(repo.unlockedMap))
	}
}

func TestUnlockServiceSecurityRules(t *testing.T) {
	coins := map[uint64]int{
		7:  50,  // User 7 has 50 coins
		8:  5,   // User 8 has 5 coins (insufficient for 10 coin episode)
		42: 100, // Author
	}
	unlockRepo := &fakeUnlockRepo{
		unlockedMap: make(map[string]bool),
		coins:       coins,
	}
	epRepo := &fakeUnlockEpRepo{}
	seriesRepo := &fakeUnlockSeriesRepo{}
	userRepo := &fakeUnlockUserRepo{coins: coins}

	svc := NewUnlockService(unlockRepo, epRepo, seriesRepo, userRepo, nil, nil)

	t.Run("Cannot unlock free episode", func(t *testing.T) {
		_, err := svc.Unlock(7, 999)
		if err == nil {
			t.Fatal("expected error unlocking free episode")
		}
	})

	t.Run("Author cannot unlock their own episode", func(t *testing.T) {
		_, err := svc.Unlock(42, 100)
		if err == nil {
			t.Fatal("expected error for author unlocking own episode")
		}
	})

	t.Run("Insufficient coins fails without deducting balance", func(t *testing.T) {
		_, err := svc.Unlock(8, 100)
		if err == nil {
			t.Fatal("expected insufficient coins error")
		}
		if coins[8] != 5 {
			t.Fatalf("coins deducted on failure! got %d, want 5", coins[8])
		}
	})

	t.Run("Sufficient coins unlocks episode and updates balance", func(t *testing.T) {
		res, err := svc.Unlock(7, 100)
		if err != nil {
			t.Fatalf("unexpected error unlocking: %v", err)
		}
		if res.CoinsSpent != 10 {
			t.Fatalf("expected 10 coins spent, got %d", res.CoinsSpent)
		}
		if coins[7] != 40 {
			t.Fatalf("expected 40 coins remaining, got %d", coins[7])
		}
		// Koin yang dibayar pembaca harus benar-benar masuk ke dompet author.
		// Author (42) mulai dengan 100; setelah satu pembelian 10 koin, saldonya
		// menjadi 110. Kalau kredit ini hilang, uang pembaca menguap.
		if coins[42] != 110 {
			t.Fatalf("author wallet not credited! got %d, want 110", coins[42])
		}
	})

	t.Run("Double purchase (already unlocked) fails without deducting coins again", func(t *testing.T) {
		_, err := svc.Unlock(7, 100)
		if err == nil {
			t.Fatal("expected error on duplicate unlock")
		}
		if coins[7] != 40 {
			t.Fatalf("coins deducted on duplicate unlock! got %d, want 40", coins[7])
		}
	})
}
