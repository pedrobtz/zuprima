# The More-Garbow-Hillstrom problems (design section 13): the 35 test
# functions of More, Garbow and Hillstrom, "Testing unconstrained
# optimization software", ACM Transactions on Mathematical Software 7(1),
# 1981, 17-41, section 3, as sums of squares f(x) = sum(r_i(x)^2), r_i
# being the paper's f_i. fixtures/problems-mgh.csv has each instance's
# dimensions, starting point and published optimum; the constants of the
# data-fitting problems (Bard, Gaussian, Meyer, Kowalik-Osborne, Osborne 1
# and 2) are here. Cross-checked once
# against funconstrain 0.1.1 (Melville) at random points, and Meyer,
# Kowalik-Osborne and Osborne 1, which NIST's StRD lists as MGH10, MGH09
# and MGH17, against NIST's certified sums of squares; see the fixture's
# header. Nothing here is called by the package: it is the test oracle's
# own code.

# The residual vector's constants, by problem.
mgh_bard_y <- c(
  0.14,
  0.18,
  0.22,
  0.25,
  0.29,
  0.32,
  0.35,
  0.39,
  0.37,
  0.58,
  0.73,
  0.96,
  1.34,
  2.10,
  4.39
)
mgh_gauss_y <- c(
  0.0009,
  0.0044,
  0.0175,
  0.0540,
  0.1295,
  0.2420,
  0.3521,
  0.3989,
  0.3521,
  0.2420,
  0.1295,
  0.0540,
  0.0175,
  0.0044,
  0.0009
)
mgh_meyer_y <- c(
  34780,
  28610,
  23650,
  19630,
  16370,
  13720,
  11540,
  9744,
  8261,
  7030,
  6005,
  5147,
  4427,
  3820,
  3307,
  2872
)
mgh_kow_osb_y <- c(
  0.1957,
  0.1947,
  0.1735,
  0.1600,
  0.0844,
  0.0627,
  0.0456,
  0.0342,
  0.0323,
  0.0235,
  0.0246
)
mgh_kow_osb_u <- c(
  4,
  2,
  1,
  0.5,
  0.25,
  0.167,
  0.125,
  0.1,
  0.0833,
  0.0714,
  0.0625
)
mgh_osborne1_y <- c(
  0.844,
  0.908,
  0.932,
  0.936,
  0.925,
  0.908,
  0.881,
  0.850,
  0.818,
  0.784,
  0.751,
  0.718,
  0.685,
  0.658,
  0.628,
  0.603,
  0.580,
  0.558,
  0.538,
  0.522,
  0.506,
  0.490,
  0.478,
  0.467,
  0.457,
  0.448,
  0.438,
  0.431,
  0.424,
  0.420,
  0.414,
  0.411,
  0.406
)
mgh_osborne2_y <- c(
  1.366,
  1.191,
  1.112,
  1.013,
  0.991,
  0.885,
  0.831,
  0.847,
  0.786,
  0.725,
  0.746,
  0.679,
  0.608,
  0.655,
  0.616,
  0.606,
  0.602,
  0.626,
  0.651,
  0.724,
  0.649,
  0.649,
  0.694,
  0.644,
  0.624,
  0.661,
  0.612,
  0.558,
  0.533,
  0.495,
  0.500,
  0.423,
  0.395,
  0.375,
  0.372,
  0.391,
  0.396,
  0.405,
  0.428,
  0.429,
  0.523,
  0.562,
  0.607,
  0.653,
  0.672,
  0.708,
  0.633,
  0.668,
  0.645,
  0.632,
  0.591,
  0.559,
  0.597,
  0.625,
  0.739,
  0.710,
  0.729,
  0.720,
  0.636,
  0.581,
  0.428,
  0.292,
  0.162,
  0.098,
  0.054
)

# The residual function of a problem with n variables and m residuals:
# x -> c(f_1(x), ..., f_m(x)).
# One constructor per function, taking the instance's n and m and returning
# x -> the residuals: each is compiled when first called twice, not all
# of them with the one that is wanted.
mgh_functions <- list(
  rosen = function(n, m) function(x) c(10 * (x[2] - x[1]^2), 1 - x[1]),
  freud_roth = function(n, m) {
    function(x) {
      c(
        -13 + x[1] + ((5 - x[2]) * x[2] - 2) * x[2],
        -29 + x[1] + ((x[2] + 1) * x[2] - 14) * x[2]
      )
    }
  },
  powell_bs = function(n, m) {
    function(x) {
      c(1e4 * x[1] * x[2] - 1, exp(-x[1]) + exp(-x[2]) - 1.0001)
    }
  },
  brown_bs = function(n, m) {
    function(x) c(x[1] - 1e6, x[2] - 2e-6, x[1] * x[2] - 2)
  },
  beale = function(n, m) {
    function(x) {
      c(1.5, 2.25, 2.625) - x[1] * (1 - x[2]^(1:3))
    }
  },
  jenn_samp = function(n, m) {
    function(x) {
      i <- seq_len(m)
      2 + 2 * i - (exp(i * x[1]) + exp(i * x[2]))
    }
  },
  helical = function(n, m) {
    function(x) {
      theta <- atan(x[2] / x[1]) / (2 * pi) + if (x[1] < 0) 0.5 else 0
      c(10 * (x[3] - 10 * theta), 10 * (sqrt(x[1]^2 + x[2]^2) - 1), x[3])
    }
  },
  bard = function(n, m) {
    function(x) {
      u <- 1:15
      v <- 16 - u
      w <- pmin(u, v)
      mgh_bard_y - (x[1] + u / (v * x[2] + w * x[3]))
    }
  },
  gauss = function(n, m) {
    function(x) {
      t <- (8 - 1:15) / 2
      x[1] * exp(-x[2] * (t - x[3])^2 / 2) - mgh_gauss_y
    }
  },
  meyer = function(n, m) {
    function(x) {
      t <- 45 + 5 * (1:16)
      x[1] * exp(x[2] / (t + x[3])) - mgh_meyer_y
    }
  },
  gulf = function(n, m) {
    function(x) {
      t <- (1:m) / 100
      y <- 25 + (-50 * log(t))^(2 / 3)
      exp(-abs(y - x[2])^x[3] / x[1]) - t
    }
  },
  box_3d = function(n, m) {
    function(x) {
      t <- 0.1 * (1:m)
      exp(-t * x[1]) - exp(-t * x[2]) - x[3] * (exp(-t) - exp(-10 * t))
    }
  },
  powell_s = function(n, m) {
    function(x) {
      c(
        x[1] + 10 * x[2],
        sqrt(5) * (x[3] - x[4]),
        (x[2] - 2 * x[3])^2,
        sqrt(10) * (x[1] - x[4])^2
      )
    }
  },
  wood = function(n, m) {
    function(x) {
      c(
        10 * (x[2] - x[1]^2),
        1 - x[1],
        sqrt(90) * (x[4] - x[3]^2),
        1 - x[3],
        sqrt(10) * (x[2] + x[4] - 2),
        (x[2] - x[4]) / sqrt(10)
      )
    }
  },
  kow_osb = function(n, m) {
    function(x) {
      u <- mgh_kow_osb_u
      mgh_kow_osb_y - x[1] * (u^2 + u * x[2]) / (u^2 + u * x[3] + x[4])
    }
  },
  brown_den = function(n, m) {
    function(x) {
      t <- (1:m) / 5
      (x[1] + t * x[2] - exp(t))^2 + (x[3] + x[4] * sin(t) - cos(t))^2
    }
  },
  osborne_1 = function(n, m) {
    function(x) {
      t <- 10 * (0:32)
      mgh_osborne1_y - (x[1] + x[2] * exp(-t * x[4]) + x[3] * exp(-t * x[5]))
    }
  },
  biggs_exp6 = function(n, m) {
    function(x) {
      t <- 0.1 * (1:m)
      y <- exp(-t) - 5 * exp(-10 * t) + 3 * exp(-4 * t)
      x[3] * exp(-t * x[1]) - x[4] * exp(-t * x[2]) + x[6] * exp(-t * x[5]) - y
    }
  },
  osborne_2 = function(n, m) {
    function(x) {
      t <- (0:64) / 10
      mgh_osborne2_y -
        (x[1] *
          exp(-t * x[5]) +
          x[2] * exp(-(t - x[9])^2 * x[6]) +
          x[3] * exp(-(t - x[10])^2 * x[7]) +
          x[4] * exp(-(t - x[11])^2 * x[8]))
    }
  },
  watson = function(n, m) {
    function(x) {
      t <- (1:29) / 29
      j <- seq_len(n)
      r <- vapply(
        t,
        function(ti) {
          sum((j[-1] - 1) * x[-1] * ti^(j[-1] - 2)) -
            sum(x * ti^(j - 1))^2 -
            1
        },
        0
      )
      c(r, x[1], x[2] - x[1]^2 - 1)
    }
  },
  ex_rosen = function(n, m) {
    function(x) {
      odd <- seq(1, n, by = 2)
      r <- numeric(n)
      r[odd] <- 10 * (x[odd + 1] - x[odd]^2)
      r[odd + 1] <- 1 - x[odd]
      r
    }
  },
  ex_powell = function(n, m) {
    function(x) {
      a <- seq(1, n, by = 4)
      r <- numeric(n)
      r[a] <- x[a] + 10 * x[a + 1]
      r[a + 1] <- sqrt(5) * (x[a + 2] - x[a + 3])
      r[a + 2] <- (x[a + 1] - 2 * x[a + 2])^2
      r[a + 3] <- sqrt(10) * (x[a] - x[a + 3])^2
      r
    }
  },
  penalty_1 = function(n, m) {
    function(x) c(sqrt(1e-5) * (x - 1), sum(x^2) - 0.25)
  },
  penalty_2 = function(n, m) {
    function(x) {
      i <- 2:n
      y <- exp(i / 10) + exp((i - 1) / 10)
      c(
        x[1] - 0.2,
        sqrt(1e-5) * (exp(x[i] / 10) + exp(x[i - 1] / 10) - y),
        sqrt(1e-5) * (exp(x[2:n] / 10) - exp(-1 / 10)),
        sum((n:1) * x^2) - 1
      )
    }
  },
  var_dim = function(n, m) {
    function(x) {
      s <- sum((1:n) * (x - 1))
      c(x - 1, s, s^2)
    }
  },
  trigon = function(n, m) {
    function(x) {
      i <- seq_len(n)
      n - sum(cos(x)) + i * (1 - cos(x)) - sin(x)
    }
  },
  brown_al = function(n, m) {
    function(x) {
      c(x[-n] + sum(x) - (n + 1), prod(x) - 1)
    }
  },
  disc_bv = function(n, m) {
    function(x) {
      h <- 1 / (n + 1)
      t <- h * (1:n)
      left <- c(0, x[-n])
      right <- c(x[-1], 0)
      2 * x - left - right + h^2 * (x + t + 1)^3 / 2
    }
  },
  disc_ie = function(n, m) {
    function(x) {
      h <- 1 / (n + 1)
      t <- h * (1:n)
      w <- (x + t + 1)^3
      vapply(
        seq_len(n),
        function(i) {
          j <- seq_len(n)
          x[i] +
            h *
              ((1 - t[i]) *
                sum((t * w)[j <= i]) +
                t[i] * sum(((1 - t) * w)[j > i])) /
              2
        },
        0
      )
    }
  },
  broyden_tri = function(n, m) {
    function(x) {
      left <- c(0, x[-n])
      right <- c(x[-1], 0)
      (3 - 2 * x) * x - left - 2 * right + 1
    }
  },
  broyden_band = function(n, m) {
    function(x) {
      vapply(
        seq_len(n),
        function(i) {
          j <- setdiff(max(1, i - 5):min(n, i + 1), i)
          x[i] * (2 + 5 * x[i]^2) + 1 - sum(x[j] * (1 + x[j]))
        },
        0
      )
    }
  },
  linfun_fr = function(n, m) {
    function(x) {
      s <- 2 * sum(x) / m
      c(x - s - 1, rep(-s - 1, m - n))
    }
  },
  linfun_r1 = function(n, m) function(x) (1:m) * sum((1:n) * x) - 1,
  linfun_r1z = function(n, m) {
    function(x) {
      j <- 2:(n - 1)
      s <- sum(j * x[j])
      i <- seq_len(m)
      r <- (i - 1) * s - 1
      r[c(1, m)] <- -1
      r
    }
  },
  chebyquad = function(n, m) {
    function(x) {
      vapply(
        seq_len(m),
        function(i) {
          # T_i at 2 x - 1, the shifted Chebyshev polynomial of the first
          # kind on [0, 1], from its closed form.
          z <- 2 * x - 1
          integral <- if (i %% 2 == 0) -1 / (i^2 - 1) else 0
          mean(cos(i * acos(pmax(-1, pmin(1, z))))) - integral
        },
        0
      )
    }
  }
)

mgh_residuals <- function(name, n, m) {
  constructor <- mgh_functions[[name]]
  if (is.null(constructor)) {
    stop("no MGH problem called ", name)
  }
  constructor(n, m)
}

# The fixture files' reader: '#' lines are the provenance header, the first
# other line names the columns, a comma separates fields and a space
# separates the numbers of a vector. Returns a data frame with the numbers
# as strings, the published ones as the paper prints them, so that
# published_resolution() can see how many digits it gave.
read_problems <- function(file) {
  path <- test_path("fixtures", file)
  lines <- readLines(path, warn = FALSE)
  lines <- lines[!startsWith(lines, "#") & nzchar(trimws(lines))]
  utils::read.csv(
    text = lines,
    colClasses = "character",
    na.strings = "",
    strip.white = TRUE
  )
}

# "a b" -> c("a", "b"); NA -> character(0).
split_words <- function(text) {
  if (is.na(text)) character(0) else strsplit(text, "[[:space:]]+")[[1]]
}

# "1 2.5 -3" -> c(1, 2.5, -3); NA -> numeric(0).
parse_vector <- function(text) {
  vapply(parse_text_vector(text), parse_number, 0, USE.NAMES = FALSE)
}

# The words of a vector as the file printed them, for published_resolution().
parse_text_vector <- function(text) {
  if (is.na(text)) {
    return(character(0))
  }
  strsplit(trimws(text), "[[:space:]]+")[[1]]
}

# A number as the file prints it: a decimal, or a quotient of two ("90/42",
# for the values the paper gives as formulas).
parse_number <- function(text) {
  parts <- as.numeric(strsplit(text, "/", fixed = TRUE)[[1]])
  stopifnot(length(parts) %in% 1:2, !anyNA(parts))
  if (length(parts) == 2) parts[[1]] / parts[[2]] else parts
}

# One unit in the last digit a published number gave. "8.21487e-3" is that
# to within 1e-8, whether the paper rounded or truncated it (it truncated
# Freudenstein and Roth's 48.98425... to 48.9842), so a value within it has
# the paper's digits. Exact numbers (0, a quotient, a bare integer) have no
# unit: they are not rounded.
published_resolution <- function(text) {
  if (is.na(text) || !grepl("^[-+]?[0-9]*[.][0-9]+([eE][-+]?[0-9]+)?$", text)) {
    return(0)
  }
  parts <- strsplit(tolower(text), "e", fixed = TRUE)[[1]]
  decimals <- nchar(sub("^[^.]*[.]", "", parts[[1]]))
  exponent <- if (length(parts) > 1) as.integer(parts[[2]]) else 0L
  10^(exponent - decimals)
}

# (x, value) at a published optimum, "to rhoend" as expect_optimum()
# measures it, the published point and value being known only to their
# printed digits: the point and the value that the paper printed stand for
# every point and value within a unit of their last digit, so the nearest
# of those is the one compared. Where the paper prints no point, or the
# minimum is not at a single point (check_x is false), the value alone.
expect_published <- function(x, value, problem, rhoend, label = problem$id) {
  within <- function(target, actual, resolution) {
    target + pmax(-resolution, pmin(resolution, actual - target))
  }
  f_star <- within(
    problem$f_star,
    value,
    published_resolution(problem$f_text)
  )
  if (identical(problem$check_x, "sharp")) {
    # A minimum where F grows like |x - x*|, not its square (Powell's
    # TRIGSABS): the value says nothing at rhoend, and Powell's table of
    # distances (his Table 3) has them near rhoend, his own NEWUOA's and
    # ours; BOBYQA's are up to 17 rhoend on macOS x86_64 and 162 rhoend on
    # Ubuntu with fused multiply-add.
    expect_lte(
      max(abs(x - problem$x_star)),
      1000 * rhoend,
      label = paste(label, "- max|x - x*|")
    )
    return(invisible())
  }
  if (
    identical(problem$check_x, "yes") && length(problem$x_star) == length(x)
  ) {
    resolution <- if (length(problem$x_text) == length(x)) {
      vapply(problem$x_text, published_resolution, 0)
    } else {
      rep(0, length(x))
    }
    x_star <- within(problem$x_star, x, resolution)
  } else {
    x_star <- x
  }
  expect_optimum(x, value, x_star, f_star, rhoend, label = label)
  if (f_star > 0) {
    # rhoend alone asks little of a small minimum (Gaussian's is 1.1e-8):
    # a thousandth of it is asked as well.
    expect_lte(
      abs(value - f_star),
      1e-3 * f_star,
      label = paste(label, "- |f - f*|, against a thousandth of f*")
    )
  }
}

# Powell's test problems (design section 13), the objective functions of
# his papers: ARWHEAD, CHROSEN and PENALTY1 of Powell, "The NEWUOA software
# for unconstrained optimization without derivatives", in Large-Scale
# Nonlinear Optimization, Springer, 2006 (DAMTP 2004/NA05), equations
# (8.9), (8.10) and (8.11); TRIGSSQS (8.5) and TRIGSABS (8.6) of the same
# paper and (7.1) of Powell, "The BOBYQA algorithm for bound constrained
# optimization without derivatives", DAMTP 2009/NA06, which are random:
# the paper says how, not with which numbers, so a seed makes an instance
# here, and the optimum is F(x*) = 0 by construction, as the papers say.
powell_function <- function(name, n, x0 = NULL, seed = NULL) {
  switch(
    name,
    arwhead = list(
      fn = function(x) sum((x[-n]^2 + x[n]^2)^2 - 4 * x[-n] + 3),
      x0 = x0
    ),
    chrosen = list(
      fn = function(x) sum(4 * (x[-n] - x[-1]^2)^2 + (1 - x[-1])^2),
      x0 = x0
    ),
    penalty1 = list(
      fn = function(x) 1e-5 * sum((x - 1)^2) + (0.25 - sum(x^2))^2,
      x0 = x0
    ),
    trigssqs = ,
    trigsabs = ,
    bobyqa71 = powell_trig(name, n, seed),
    stop("no Powell problem called ", name)
  )
}

# The random trigonometric problems: F(x) = sum over i = 1, ..., 2n of
# g(b_i - sum_j (S_ij sin(theta_j x_j) + C_ij cos(theta_j x_j))), g the
# square (TRIGSSQS and BOBYQA's (7.1)) or the absolute value (TRIGSABS).
# S and C are random integers from [-100, 100]; theta_j is sampled from the
# logarithmic distribution on [0.1, 1] (TRIGSSQS), is 1 (TRIGSABS) or is
# 1 / sigma_j, sigma_j random in [1, 10] ((7.1)); b is set so that F(x*)
# is 0, at x*_j = xhat_j / theta_j with xhat_j uniform on [-pi, pi]; the
# start is (xhat_j + 0.1 yhat_j) / theta_j, yhat_j uniform on [-pi, pi]
# (TRIGSSQS, TRIGSABS) or x*_j + sigma_j z_j, z_j uniform on [-pi / 10,
# pi / 10] ((7.1)).
powell_trig <- function(name, n, seed) {
  withr::with_seed(
    seed,
    {
      S <- matrix(sample(-100:100, 2 * n * n, replace = TRUE), 2 * n, n)
      C <- matrix(sample(-100:100, 2 * n * n, replace = TRUE), 2 * n, n)
      theta <- switch(
        name,
        trigssqs = exp(stats::runif(n, log(0.1), 0)),
        trigsabs = rep(1, n),
        bobyqa71 = 1 / stats::runif(n, 1, 10)
      )
      xhat <- stats::runif(n, -pi, pi)
      x_star <- xhat / theta
      x0 <- if (name == "bobyqa71") {
        x_star + stats::runif(n, -pi / 10, pi / 10) / theta
      } else {
        (xhat + 0.1 * stats::runif(n, -pi, pi)) / theta
      }
    },
    .rng_kind = "Mersenne-Twister",
    .rng_normal_kind = "Inversion",
    .rng_sample_kind = "Rejection"
  )
  model <- function(x) drop(S %*% sin(theta * x) + C %*% cos(theta * x))
  b <- model(x_star)
  residuals <- function(x) b - model(x)
  list(
    fn = if (name == "trigsabs") {
      function(x) sum(abs(residuals(x)))
    } else {
      function(x) sum(residuals(x)^2)
    },
    x0 = x0,
    x_star = x_star
  )
}

# The instances of a fixture as the tests use them: a list with the
# objective, the starting point and the published optimum.
problem_instances <- function(file) {
  rows <- read_problems(file)
  lapply(seq_len(nrow(rows)), function(k) {
    row <- rows[k, ]
    n <- as.integer(row$n)
    m <- as.integer(row$m)
    x0 <- parse_vector(row$x0)
    x_star <- parse_vector(row$x_star)
    if (identical(row$family, "mgh")) {
      residuals <- mgh_residuals(row$name, n, m)
      fn <- function(x) sum(residuals(x)^2)
    } else {
      made <- powell_function(row$name, n, x0, as.integer(row$seed))
      fn <- made$fn
      if (!is.null(made$x_star)) {
        x_star <- made$x_star
        x0 <- made$x0
      }
    }
    f_other <- if (is.na(row$other_minima)) {
      character(0)
    } else {
      strsplit(row$other_minima, ";", fixed = TRUE)[[1]]
    }
    list(
      id = row$id,
      name = row$name,
      n = n,
      m = m,
      fn = fn,
      x0 = x0,
      f_star = parse_number(row$f_star),
      f_text = row$f_star,
      x_star = x_star,
      x_text = parse_text_vector(row$x_star),
      check_x = row$check_x,
      other_minima = lapply(f_other, function(item) {
        parts <- strsplit(item, "|", fixed = TRUE)[[1]]
        list(
          f = parse_number(parts[[1]]),
          f_text = parts[[1]],
          x = if (length(parts) > 1) parse_vector(parts[[2]]) else numeric(0)
        )
      }),
      solvers = split_words(row$solvers),
      minqa = split_words(row$minqa),
      minqa_stalls = split_words(row$minqa_stalls),
      rhobeg = as.numeric(row$rhobeg),
      rhoend = as.numeric(row$rhoend),
      maxfun = as.integer(row$maxfun),
      lower = as.numeric(row$lower),
      upper = as.numeric(row$upper),
      published_nf = row$published_nf,
      source = row$source,
      note = row$note
    )
  })
}

# The instances of a fixture file, read once: the files do not change while
# the tests run.
problem_cache <- new.env()
problems <- function(file) {
  if (is.null(problem_cache[[file]])) {
    assign(file, problem_instances(file), envir = problem_cache)
  }
  problem_cache[[file]]
}

# One instance through prima_minimize() with the settings of its row. BOBYQA
# gets the row's bounds, the other solvers none. A run is made once and kept:
# the solver tests and the comparison with minqa read the same one.
run_cache <- new.env()
run_problem <- function(problem, solver) {
  key <- paste(problem$id, solver)
  if (is.null(run_cache[[key]])) {
    assign(key, run_problem_once(problem, solver), envir = run_cache)
  }
  run_cache[[key]]
}

run_problem_once <- function(problem, solver) {
  prima_minimize(
    problem$fn,
    problem$x0,
    method = solver,
    lower = if (solver == "bobyqa") problem$lower,
    upper = if (solver == "bobyqa") problem$upper,
    control = prima_control(
      rhobeg = problem$rhobeg,
      rhoend = problem$rhoend,
      maxfun = problem$maxfun
    )
  )
}

# The same instance through minqa, with the same settings: npt is PRIMA's
# default, 2n + 1, which minqa takes if told (UOBYQA takes none).
run_minqa <- function(problem, solver) {
  control <- list(
    rhobeg = problem$rhobeg,
    rhoend = problem$rhoend,
    maxfun = problem$maxfun
  )
  if (solver != "uobyqa") {
    control$npt <- 2L * problem$n + 1L
  }
  switch(
    solver,
    newuoa = minqa::newuoa(problem$x0, problem$fn, control = control),
    uobyqa = minqa::uobyqa(problem$x0, problem$fn, control = control),
    bobyqa = minqa::bobyqa(
      problem$x0,
      problem$fn,
      lower = rep(problem$lower, problem$n),
      upper = rep(problem$upper, problem$n),
      control = control
    )
  )
}

# Evaluation counts are recorded, not asserted (design section 13): one
# table in the test log, a row per instance.
record_counts <- function(title, counts) {
  message(
    "\n",
    title,
    "\n",
    paste(
      utils::capture.output(print(counts, row.names = FALSE)),
      collapse = "\n"
    )
  )
}

# The outcomes of the expectations in `code`, "success" or "failure" each,
# without reporting them to the test that runs it: for testing an
# expectation that makes several, which expect_success() and
# expect_failure() take only singly.
expectation_outcomes <- function(code) {
  outcomes <- character()
  withCallingHandlers(
    code,
    expectation = function(e) {
      outcomes <<- c(
        outcomes,
        if (inherits(e, "expectation_success")) "success" else "failure"
      )
      invokeRestart("continue_test")
    }
  )
  outcomes
}

# Does (x, value) reach the published optimum of `problem` to rhoend?
reaches_published <- function(x, value, problem, rhoend) {
  !("failure" %in%
    expectation_outcomes(expect_published(x, value, problem, rhoend)))
}

# Each solver on each instance that lists it, to the instance's own
# rhoend: the published optimum within what expect_published() allows, the run
# converged, the value and x consistent (fn at x is value, exactly).
expect_reaches_published <- function(file, solver) {
  counts <- data.frame()
  for (p in problems(file)) {
    if (!solver %in% p$solvers) {
      next
    }
    label <- paste(p$id, solver)
    result <- run_problem(p, solver)
    expect_identical(result$status, "small_trust_region", label = label)
    expect_true(result$success, label = label)
    expect_identical(result$method, solver, label = label)
    expect_identical(result$value, p$fn(result$x), label = label)
    expect_published(result$x, result$value, p, p$rhoend, label = label)
    counts <- rbind(
      counts,
      data.frame(
        problem = p$id,
        value = signif(result$value, 6),
        zuprima = result$evaluations,
        published = p$published_nf
      )
    )
  }
  expect_gt(nrow(counts), 0)
  record_counts(paste(solver, "on", file, "(evaluations)"), counts)
}
