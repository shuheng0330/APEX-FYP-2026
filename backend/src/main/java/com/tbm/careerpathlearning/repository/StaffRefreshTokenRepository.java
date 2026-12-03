package com.tbm.careerpathlearning.repository;

import com.tbm.careerpathlearning.model.StaffRefreshToken;
import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

@Repository
public interface StaffRefreshTokenRepository extends JpaRepository<StaffRefreshToken, UUID> {

    @Query("SELECT srt FROM StaffRefreshToken srt WHERE srt.staffId IN (:staffIds)")
    List<StaffRefreshToken> findAllByIdIn(@Param("staffIds") Set<UUID> staffIds);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    Optional<StaffRefreshToken> getByToken(String token);

    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("UPDATE StaffRefreshToken srt SET srt.token = null WHERE srt.token = :token")
    void revokeByToken(@Param("token") String token);
}
