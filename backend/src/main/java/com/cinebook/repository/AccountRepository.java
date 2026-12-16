package com.cinebook.repository;

import com.cinebook.auth.CineBookPrincipal;
import com.cinebook.auth.Role;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.stereotype.Repository;

import java.util.ArrayList;
import java.util.List;

@Repository
public class AccountRepository implements UserDetailsService {
    private final JdbcTemplate jdbc;

    public AccountRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    public CineBookPrincipal loadUserByUsername(String username) {
        return jdbc.query("""
                SELECT u.UserId, u.Username, u.PasswordHash, u.IsActive, r.RoleCode
                FROM dbo.Users u
                JOIN dbo.UserRoles ur ON ur.UserId = u.UserId
                JOIN dbo.Roles r ON r.RoleId = ur.RoleId
                WHERE u.Username = ?
                ORDER BY r.RoleCode
                """, rows -> {
            if (!rows.next()) {
                throw new UsernameNotFoundException("Invalid credentials.");
            }
            int id = rows.getInt("UserId");
            String name = rows.getString("Username");
            String hash = rows.getString("PasswordHash");
            boolean active = rows.getBoolean("IsActive");
            List<Role> roles = new ArrayList<>();
            do {
                roles.add(Role.valueOf(rows.getString("RoleCode")));
            } while (rows.next());
            return new CineBookPrincipal(id, name, hash, active, roles);
        }, username);
    }
}
