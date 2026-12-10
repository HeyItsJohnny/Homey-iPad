# Cookbook meal type backend compatibility

## Confirmed naming incompatibility

The requested stored value **`beverage` is not supported by the current hosted Recipe V2 contract**. This requirement remains unfulfilled pending a separately authorized backend contract change. The scanner displays **Beverage**, but writes the existing supported **`drink`** value so current saves remain functional. This is an explicit compatibility mapping, not a claim that `beverage` is stored.

Read-only catalog inspection matched the repository's configured Supabase project `czddjigvnliclcjyxqoc` (Homey). Inspected definitions:

- `public.save_meal_recipe_v2` delegates to `homey_recipe_private.cookbook_save_home`.
- `public.save_global_recipe_v2` validates through `homey_recipe_private.cookbook_recipe` before submission.
- `homey_recipe_private.cookbook_recipe` accepts at most six meal types and rejects values outside `breakfast`, `lunch`, `dinner`, `snack`, `dessert`, `drink`. A payload containing `beverage` raises `Invalid meal type`.
- `homey_recipe_private.cookbook_save_home` uses that same validator and casts incoming values to `public.meal_type[]`.
- Catalog inspection of `public.meal_type` returned exactly `breakfast`, `lunch`, `dinner`, `snack`, `dessert`, `drink`; there is no `beverage` enum value.

Only `pg_proc`/`pg_namespace` function definitions and `pg_enum`/`pg_type` metadata were queried. No business function was invoked, no recipe/household/auth rows were selected, and no hosted mutations occurred.

## Client behavior and remaining work

The scanner's fixed six-option list reuses `.drink` for its **Beverage** bubble. Drafts and outgoing V2 payloads retain the existing `drink` raw value. Optional extraction `meal_types`, Home typed decoding and Community meal-type mapping accept `beverage` as an alias for that value; neither spelling is silently dropped. Existing `drink` recipes remain readable and writable. Other screens keep their existing Drink label/order.

To store `beverage` literally, a separate approved backend task must coordinate the validator, enum/storage representation, Home and Community persistence/retrieval, existing consumers, and the client wire mapping. This implementation makes no backend deployment or data migration. Changing only the iPad encoder to `beverage` would cause both supported save paths to reject the recipe.
