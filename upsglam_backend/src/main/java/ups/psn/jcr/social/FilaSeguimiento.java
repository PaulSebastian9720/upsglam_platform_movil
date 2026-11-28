package ups.psn.jcr.social;

import java.time.Instant;

/** Perfil de una lista de seguidores o de seguidos con la fecha en que se creó la relación. */
record FilaSeguimiento(FilaPerfilSocial perfil, Instant creado) {
}
