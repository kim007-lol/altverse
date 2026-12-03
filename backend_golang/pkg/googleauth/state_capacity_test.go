package googleauth

import (
	"testing"
	"time"
)

func TestStateCapacityEvictsOnlyOldestOnTimestampTie(t *testing.T) {
	s := NewStateStore(time.Minute, func() time.Time { return time.Unix(1000, 0) })
	s.max = 2
	first, _ := s.Issue(StateData{})
	second, _ := s.Issue(StateData{})
	third, _ := s.Issue(StateData{})
	if _, ok := s.Consume(first); ok {
		t.Fatal("oldest state remained")
	}
	if _, ok := s.Consume(second); !ok {
		t.Fatal("capacity eviction expired an unrelated login")
	}
	if _, ok := s.Consume(third); !ok {
		t.Fatal("new state was not stored")
	}
}
