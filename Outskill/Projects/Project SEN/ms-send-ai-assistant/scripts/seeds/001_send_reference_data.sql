-- Seed: SEND categories and conditions (N00166 — England)

-- ── Categories ────────────────────────────────────────────────────────────────
INSERT INTO send_categories (name) VALUES
  ('Communication & Interaction'),
  ('Sensory & Physical'),
  ('Cognition & Learning'),
  ('Social, Emotional & Mental Health'),
  ('Other')
ON CONFLICT (name) DO NOTHING;

-- ── Conditions ────────────────────────────────────────────────────────────────
INSERT INTO send_conditions (code, description, category_id, notes) VALUES
  -- Communication & Interaction
  ('ASD',  'Autistic Spectrum Disorder',
    (SELECT id FROM send_categories WHERE name = 'Communication & Interaction'),
    'Includes autism, Asperger''s, PDA profile'),
  ('SLCN', 'Speech, Language & Communication Needs',
    (SELECT id FROM send_categories WHERE name = 'Communication & Interaction'),
    NULL),

  -- Sensory & Physical
  ('HI',   'Hearing Impairment',
    (SELECT id FROM send_categories WHERE name = 'Sensory & Physical'),
    NULL),
  ('VI',   'Visual Impairment',
    (SELECT id FROM send_categories WHERE name = 'Sensory & Physical'),
    NULL),
  ('MSI',  'Multi-Sensory Impairment',
    (SELECT id FROM send_categories WHERE name = 'Sensory & Physical'),
    'Deafblind'),
  ('PD',   'Physical Disability',
    (SELECT id FROM send_categories WHERE name = 'Sensory & Physical'),
    NULL),

  -- Cognition & Learning
  ('MLD',  'Moderate Learning Difficulty',
    (SELECT id FROM send_categories WHERE name = 'Cognition & Learning'),
    NULL),
  ('SLD',  'Severe Learning Difficulty',
    (SELECT id FROM send_categories WHERE name = 'Cognition & Learning'),
    NULL),
  ('PMLD', 'Profound & Multiple Learning Difficulty',
    (SELECT id FROM send_categories WHERE name = 'Cognition & Learning'),
    NULL),
  ('SpLD', 'Specific Learning Difficulty',
    (SELECT id FROM send_categories WHERE name = 'Cognition & Learning'),
    'Includes dyslexia, dyspraxia, dyscalculia'),

  -- Social, Emotional & Mental Health
  ('SEMH', 'Social, Emotional & Mental Health',
    (SELECT id FROM send_categories WHERE name = 'Social, Emotional & Mental Health'),
    'Includes ADHD, attachment, anxiety'),

  -- Other
  ('OTH',  'Other Difficulty / Disability',
    (SELECT id FROM send_categories WHERE name = 'Other'),
    NULL),
  ('NSA',  'Not Specified',
    (SELECT id FROM send_categories WHERE name = 'Other'),
    'Use where type not yet determined')

ON CONFLICT (code) DO NOTHING;
