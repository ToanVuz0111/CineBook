package com.cinebook.auth;

import com.cinebook.service.HealthService;
import com.cinebook.repository.AccountRepository;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Validator;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;
import tools.jackson.databind.ObjectMapper;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.*;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
class SecurityFoundationTests {
    @Autowired WebApplicationContext context;
    @Autowired ObjectMapper mapper;
    @Autowired Validator validator;
    @MockitoBean HealthService health;
    @MockitoBean AccountRepository accounts;
    @Autowired LoginSession loginSession;
    @Autowired PasswordEncoder encoder;
    MockMvc mvc;
    MockMvc authorizationMvc;

    @BeforeEach
    void setup() {
        mvc = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
        // Only requests allowed through Spring Security reach this filter. Stop before MVC dispatch.
        authorizationMvc = MockMvcBuilders.webAppContextSetup(context)
                .apply(springSecurity())
                .addFilter((request, response, chain) ->
                        ((HttpServletResponse) response).setStatus(HttpServletResponse.SC_NO_CONTENT))
                .build();
    }

    @Test
    void bothHealthRoutesReachTheirControllersAnonymously() throws Exception {
        mvc.perform(get("/api/health")).andExpect(status().isOk()).andExpect(jsonPath("$.status").value("UP"));
        when(health.checkDatabase()).thenThrow(new DataAccessResourceFailureException("offline"));
        mvc.perform(get("/api/health/database")).andExpect(status().isServiceUnavailable())
                .andExpect(jsonPath("$.connected").value(false));
    }

    @Test
    void authWritesRequireCsrfEvenBeforeLogin() throws Exception {
        for (String action : new String[]{"register", "login", "logout"}) {
            mvc.perform(post("/api/auth/" + action)).andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.code").value("ACCESS_DENIED"));
        }
        var result = mvc.perform(get("/api/auth/csrf")).andExpect(status().isOk())
                .andExpect(jsonPath("$.headerName").value("X-CSRF-TOKEN")).andReturn();
        var token = mapper.readTree(result.getResponse().getContentAsString()).get("token").asString();
        var session = (MockHttpSession) result.getRequest().getSession(false);
        assertThat(session).isNotNull();
        mvc.perform(post("/api/auth/logout").session(session).header("X-CSRF-TOKEN", token))
                .andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("AUTHENTICATION_REQUIRED"));
    }

    @Test
    void guestsCanLoadThePublicPagesAndLocalAssets() throws Exception {
        for (String path : List.of("/index.html", "/login.html", "/register.html")) {
            mvc.perform(get(path)).andExpect(status().isOk())
                    .andExpect(content().contentTypeCompatibleWith("text/html"))
                    .andExpect(content().string(org.hamcrest.Matchers.containsString("CineBook")));
        }
        for (String path : List.of("/css/bootstrap.min.css", "/css/cinebook.css", "/assets/cinema.jpg",
                "/js/api.js", "/js/auth.js", "/js/navigation.js", "/js/page.js")) {
            mvc.perform(get(path)).andExpect(status().isOk());
        }
    }

    @Test
    void privatePagesEnforceEveryRoleOnDirectNavigation() throws Exception {
        for (Role required : Role.values()) {
            String path = "/" + required.name().toLowerCase(java.util.Locale.ROOT) + "/index.html";
            mvc.perform(get(path)).andExpect(redirectedUrl("/login.html"));
            for (Role actual : Role.values()) {
                mvc.perform(get(path).with(user("member").roles(actual.name())))
                        .andExpect(status().is(actual == required ? 200 : 403));
            }
            mvc.perform(get(path).with(user("multi").roles("ADMIN", "STAFF", "CUSTOMER")))
                    .andExpect(status().isOk());
        }
        mvc.perform(get("/api/auth/me")).andExpect(status().isUnauthorized());
    }

    @Test
    void authorizationDistinguishesMethodsRolesAndDeniedRoutes() throws Exception {
        authorizationMvc.perform(get("/api/movies/1")).andExpect(status().isNoContent());
        authorizationMvc.perform(post("/api/movies").with(csrf())).andExpect(status().isUnauthorized());
        authorizationMvc.perform(post("/api/movies").with(csrf()).with(user("staff").roles("STAFF")))
                .andExpect(status().isForbidden()).andExpect(jsonPath("$.message").value("Access denied."));
        authorizationMvc.perform(post("/api/movies").with(csrf()).with(user("admin").roles("ADMIN")))
                .andExpect(status().isNoContent());
        authorizationMvc.perform(get("/api/bookings/me").with(user("staff").roles("STAFF"))).andExpect(status().isForbidden());
        authorizationMvc.perform(get("/api/bookings/1").with(user("staff").roles("STAFF"))).andExpect(status().isNoContent());
        authorizationMvc.perform(get("/api/admin/users").with(user("admin").roles("ADMIN"))).andExpect(status().isForbidden());
    }

    @Test
    void successfulAuthenticationRotatesSessionAndInvalidatesPriorCsrfToken() throws Exception {
        var issued = mvc.perform(get("/api/auth/csrf")).andReturn();
        var session = (MockHttpSession) issued.getRequest().getSession(false);
        String oldId = session.getId();
        String token = mapper.readTree(issued.getResponse().getContentAsString()).get("token").asString();
        var principal = new CineBookPrincipal(7, "reader", encoder.encode("test credential"), true,
                List.of(Role.CUSTOMER));
        when(accounts.loadUserByUsername("reader")).thenReturn(principal);
        when(accounts.isActive(7)).thenReturn(true);
        var request = new MockHttpServletRequest();
        request.setSession(session);
        request.setRequestedSessionId(oldId);
        request.setRequestedSessionIdValid(true);
        try {
            var identity = loginSession.signIn(new AuthDtos.LoginRequest("reader", "test credential"),
                    request, new MockHttpServletResponse());
            assertThat(identity.userId()).isEqualTo(7);
            assertThat(principal.getPassword()).isNull();
            assertThat(session.getId()).isNotEqualTo(oldId);
        } finally {
            SecurityContextHolder.clearContext();
        }
        authorizationMvc.perform(post("/api/bookings").session(session).header("X-CSRF-TOKEN", token))
                .andExpect(status().isForbidden());
        authorizationMvc.perform(get("/api/bookings/me").session(session)).andExpect(status().isNoContent());
    }

    @Test
    void validatesUtf8ByteLimitWithoutChangingPassword() {
        String password = " " + "é".repeat(35) + " ";
        var registration = new AuthDtos.RegisterRequest("  alice ", password, "Alice", null);
        assertThat(registration.username()).isEqualTo("alice");
        assertThat(registration.password()).isEqualTo(password);
        assertThat(validator.validate(registration)).isEmpty();
        var login = new AuthDtos.LoginRequest(" alice ", password + "a");
        assertThat(login.username()).isEqualTo("alice");
        assertThat(validator.validate(login)).hasSize(1);
    }
}
