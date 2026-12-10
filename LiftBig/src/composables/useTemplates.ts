import { ref } from 'vue'
import type { TemplateFolder, WorkoutTemplate } from '@/types/workout'
import { BUNS_AND_THIGHS_FOLDER, BUNS_AND_THIGHS_PLANS } from '@/utils/bunsAndThighsPlans'
import {
  CALISTHENICS_FULL_BODY_FOLDER,
  CALISTHENICS_FULL_BODY_PLANS,
  DEFAULT_PLANS,
  SBD_STRENGTH_FOLDER,
  SBD_STRENGTH_PLANS,
} from '@/utils/defaultPlans'
import {
  JOEY_CUT_SPLIT_FOLDER,
  JOEY_CUT_SPLIT_PLANS,
  JOEY_SUMMER_LEGACY_PLAN_IDS,
  LEGACY_JOEY_SUMMER_FOLDER_ID,
  LEGACY_JOEY_SUMMER_FOLDER_NAME,
} from '@/utils/joeySummerCutSplitPlans'
import { reorderSeededFolderPlans } from '@/utils/folderPlanSort'
import { JOEY_C4_FOLDER, JOEY_C4_PLANS } from '@/utils/joeyC4'
import { JOEY_C5_FOLDER, JOEY_C5_PLANS } from '@/utils/joeyC5'
import { JTC27_1_FOLDER, JTC27_1_PLANS } from '@/utils/jtc27_1'
import { CODYS_SPLIT_FOLDER, CODYS_SPLIT_PLANS } from '@/utils/codysSplit'
import { JOEY_FALL_BULK_FOLDER, JOEY_FALL_BULK_PLANS } from '@/utils/joeyFallBulk'
import { JOEY_FALL_BULK_V2_FOLDER, JOEY_FALL_BULK_V2_PLANS } from '@/utils/joeyFallBulkV2'
import { JOEY_SUMMER_PLAN2_FOLDER, JOEY_SUMMER_PLAN2_PLANS } from '@/utils/joeySummerPlan2'
import {
  ALL_GUIDED_FOLDERS,
  ALL_GUIDED_PLANS,
} from '@/utils/guidedPlans'
import { LIFTBIG_LEGACY_STORAGE_KEY_ALIASES, LIFTBIG_STORAGE_KEYS } from '@/utils/liftbigStorageKeys'
import { loadJsonWithRecovery, saveJson } from '@/utils/storage'

const KEY = LIFTBIG_STORAGE_KEYS.templates

function clonePlans(plans: WorkoutTemplate[]): WorkoutTemplate[] {
  return JSON.parse(JSON.stringify(plans)) as WorkoutTemplate[]
}

function cloneFolders(folders: TemplateFolder[]): TemplateFolder[] {
  return JSON.parse(JSON.stringify(folders)) as TemplateFolder[]
}

type TemplatesState = {
  templates: WorkoutTemplate[]
  folders: TemplateFolder[]
}

function ensureProgramSeeds(state: TemplatesState): TemplatesState {
  const hasFolder = state.folders.some((folder) => folder.id === SBD_STRENGTH_FOLDER.id)
  const withSbdFolder = hasFolder
    ? state.folders.map((folder) =>
        folder.id === SBD_STRENGTH_FOLDER.id
          ? { ...folder, name: SBD_STRENGTH_FOLDER.name, purpose: SBD_STRENGTH_FOLDER.purpose }
          : folder,
      )
    : [...state.folders, ...cloneFolders([SBD_STRENGTH_FOLDER])]
  const hasCalisFolder = withSbdFolder.some((folder) => folder.id === CALISTHENICS_FULL_BODY_FOLDER.id)
  const withCalisFolders = hasCalisFolder
    ? withSbdFolder.map((folder) =>
        folder.id === CALISTHENICS_FULL_BODY_FOLDER.id
          ? {
              ...folder,
              name: CALISTHENICS_FULL_BODY_FOLDER.name,
              purpose: CALISTHENICS_FULL_BODY_FOLDER.purpose,
            }
          : folder,
      )
    : [...withSbdFolder, ...cloneFolders([CALISTHENICS_FULL_BODY_FOLDER])]
  const hasBunsFolder = withCalisFolders.some((folder) => folder.id === BUNS_AND_THIGHS_FOLDER.id)
  const withBunsFolders = hasBunsFolder
    ? withCalisFolders.map((folder) =>
        folder.id === BUNS_AND_THIGHS_FOLDER.id
          ? {
              ...folder,
              name: BUNS_AND_THIGHS_FOLDER.name,
              purpose: BUNS_AND_THIGHS_FOLDER.purpose,
            }
          : folder,
      )
    : [...withCalisFolders, ...cloneFolders([BUNS_AND_THIGHS_FOLDER])]

  const legacyJoeyFolderIds = new Set(
    withBunsFolders
      .filter(
        (f) => f.id === LEGACY_JOEY_SUMMER_FOLDER_ID || f.name === LEGACY_JOEY_SUMMER_FOLDER_NAME,
      )
      .map((f) => f.id),
  )
  let templates = state.templates.map((template) => {
    const legacyJoeyPlan = JOEY_SUMMER_LEGACY_PLAN_IDS.includes(template.id)
    const inLegacyFolder =
      template.folderId != null && legacyJoeyFolderIds.has(template.folderId)
    if (legacyJoeyPlan || inLegacyFolder) {
      return { ...template, folderId: null }
    }
    return template
  })
  let folders = withBunsFolders.filter((f) => !legacyJoeyFolderIds.has(f.id))

  const hasCutSplitFolder = folders.some((folder) => folder.id === JOEY_CUT_SPLIT_FOLDER.id)
  folders = hasCutSplitFolder
    ? folders.map((folder) =>
        folder.id === JOEY_CUT_SPLIT_FOLDER.id
          ? {
              ...folder,
              name: JOEY_CUT_SPLIT_FOLDER.name,
              purpose: JOEY_CUT_SPLIT_FOLDER.purpose,
            }
          : folder,
      )
    : [...folders, ...cloneFolders([JOEY_CUT_SPLIT_FOLDER])]

  const hasSummerPlan2Folder = folders.some((folder) => folder.id === JOEY_SUMMER_PLAN2_FOLDER.id)
  folders = hasSummerPlan2Folder
    ? folders.map((folder) =>
        folder.id === JOEY_SUMMER_PLAN2_FOLDER.id
          ? {
              ...folder,
              name: JOEY_SUMMER_PLAN2_FOLDER.name,
              purpose: JOEY_SUMMER_PLAN2_FOLDER.purpose,
            }
          : folder,
      )
    : [...folders, ...cloneFolders([JOEY_SUMMER_PLAN2_FOLDER])]

  const hasFallBulkFolder = folders.some((folder) => folder.id === JOEY_FALL_BULK_FOLDER.id)
  folders = hasFallBulkFolder
    ? folders.map((folder) =>
        folder.id === JOEY_FALL_BULK_FOLDER.id
          ? {
              ...folder,
              name: JOEY_FALL_BULK_FOLDER.name,
              purpose: JOEY_FALL_BULK_FOLDER.purpose,
            }
          : folder,
      )
    : [...folders, ...cloneFolders([JOEY_FALL_BULK_FOLDER])]

  const hasFallBulkV2Folder = folders.some((folder) => folder.id === JOEY_FALL_BULK_V2_FOLDER.id)
  folders = hasFallBulkV2Folder
    ? folders.map((folder) =>
        folder.id === JOEY_FALL_BULK_V2_FOLDER.id
          ? {
              ...folder,
              name: JOEY_FALL_BULK_V2_FOLDER.name,
              purpose: JOEY_FALL_BULK_V2_FOLDER.purpose,
            }
          : folder,
      )
    : [...folders, ...cloneFolders([JOEY_FALL_BULK_V2_FOLDER])]

  const hasJoeyC4Folder = folders.some((folder) => folder.id === JOEY_C4_FOLDER.id)
  folders = hasJoeyC4Folder
    ? folders.map((folder) =>
        folder.id === JOEY_C4_FOLDER.id
          ? {
              ...folder,
              name: JOEY_C4_FOLDER.name,
              purpose: JOEY_C4_FOLDER.purpose,
            }
          : folder,
      )
    : [...folders, ...cloneFolders([JOEY_C4_FOLDER])]

  const legacyJoeyC5FolderId = 'folder-joey-c5'
  templates = templates.filter(
    (template) =>
      template.folderId !== legacyJoeyC5FolderId &&
      !template.id.startsWith('plan-joey-c5'),
  )
  folders = folders.filter((folder) => folder.id !== legacyJoeyC5FolderId)

  const hasJoeyC5Folder = folders.some((folder) => folder.id === JOEY_C5_FOLDER.id)
  folders = hasJoeyC5Folder
    ? folders.map((folder) =>
        folder.id === JOEY_C5_FOLDER.id
          ? {
              ...folder,
              name: JOEY_C5_FOLDER.name,
              purpose: JOEY_C5_FOLDER.purpose,
            }
          : folder,
      )
    : [...folders, ...cloneFolders([JOEY_C5_FOLDER])]

  const hasJtc27Folder = folders.some((folder) => folder.id === JTC27_1_FOLDER.id)
  folders = hasJtc27Folder
    ? folders.map((folder) =>
        folder.id === JTC27_1_FOLDER.id
          ? {
              ...folder,
              name: JTC27_1_FOLDER.name,
              purpose: JTC27_1_FOLDER.purpose,
            }
          : folder,
      )
    : [...folders, ...cloneFolders([JTC27_1_FOLDER])]

  const hasCodysSplitFolder = folders.some((folder) => folder.id === CODYS_SPLIT_FOLDER.id)
  folders = hasCodysSplitFolder
    ? folders.map((folder) =>
        folder.id === CODYS_SPLIT_FOLDER.id
          ? {
              ...folder,
              name: CODYS_SPLIT_FOLDER.name,
              purpose: CODYS_SPLIT_FOLDER.purpose,
            }
          : folder,
      )
    : [...folders, ...cloneFolders([CODYS_SPLIT_FOLDER])]

  // Newest Joey program first, then C5/C4, then Fall Bulk v3 / original Fall Bulk.
  folders = [
    ...folders.filter((folder) => folder.id === JTC27_1_FOLDER.id),
    ...folders.filter((folder) => folder.id === JOEY_C5_FOLDER.id),
    ...folders.filter((folder) => folder.id === JOEY_C4_FOLDER.id),
    ...folders.filter((folder) => folder.id === JOEY_FALL_BULK_V2_FOLDER.id),
    ...folders.filter((folder) => folder.id === JOEY_FALL_BULK_FOLDER.id),
    ...folders.filter(
      (folder) =>
        folder.id !== JTC27_1_FOLDER.id &&
        folder.id !== JOEY_C5_FOLDER.id &&
        folder.id !== JOEY_C4_FOLDER.id &&
        folder.id !== JOEY_FALL_BULK_V2_FOLDER.id &&
        folder.id !== JOEY_FALL_BULK_FOLDER.id,
    ),
  ]

  for (const guidedFolder of ALL_GUIDED_FOLDERS) {
    const hasGuided = folders.some((folder) => folder.id === guidedFolder.id)
    folders = hasGuided
      ? folders.map((folder) =>
          folder.id === guidedFolder.id
            ? { ...folder, name: guidedFolder.name, purpose: guidedFolder.purpose }
            : folder,
        )
      : [...folders, ...cloneFolders([guidedFolder])]
  }

  const existingIds = new Set(templates.map((template) => template.id))
  const missingSbdPlans = SBD_STRENGTH_PLANS.filter((template) => !existingIds.has(template.id))
  const missingCalisPlans = CALISTHENICS_FULL_BODY_PLANS.filter((template) => !existingIds.has(template.id))
  const missingBunsPlans = BUNS_AND_THIGHS_PLANS.filter((template) => !existingIds.has(template.id))
  const missingCutSplitPlans = JOEY_CUT_SPLIT_PLANS.filter((template) => !existingIds.has(template.id))
  const missingSummerPlan2Plans = JOEY_SUMMER_PLAN2_PLANS.filter((template) => !existingIds.has(template.id))
  const missingFallBulkPlans = JOEY_FALL_BULK_PLANS.filter((template) => !existingIds.has(template.id))
  const missingFallBulkV2Plans = JOEY_FALL_BULK_V2_PLANS.filter((template) => !existingIds.has(template.id))
  const missingJoeyC4Plans = JOEY_C4_PLANS.filter((template) => !existingIds.has(template.id))
  const missingJoeyC5Plans = JOEY_C5_PLANS.filter((template) => !existingIds.has(template.id))
  const missingJtc27Plans = JTC27_1_PLANS.filter((template) => !existingIds.has(template.id))
  const missingCodysSplitPlans = CODYS_SPLIT_PLANS.filter((template) => !existingIds.has(template.id))
  const missingDefaultPlans = DEFAULT_PLANS.filter((template) => !existingIds.has(template.id))
  const missingGuidedPlans = ALL_GUIDED_PLANS.filter((template) => !existingIds.has(template.id))
  const missingPlans = [
    ...missingSbdPlans,
    ...missingCalisPlans,
    ...missingBunsPlans,
    ...missingCutSplitPlans,
    ...missingSummerPlan2Plans,
    ...missingFallBulkPlans,
    ...missingFallBulkV2Plans,
    ...missingJoeyC4Plans,
    ...missingJoeyC5Plans,
    ...missingJtc27Plans,
    ...missingCodysSplitPlans,
    ...missingDefaultPlans,
    ...missingGuidedPlans,
  ]
  templates = missingPlans.length > 0 ? [...templates, ...clonePlans(missingPlans)] : templates

  const seededById = new Map([
    ...BUNS_AND_THIGHS_PLANS.map((plan) => [plan.id, plan] as const),
    ...JOEY_CUT_SPLIT_PLANS.map((plan) => [plan.id, plan] as const),
    ...JOEY_SUMMER_PLAN2_PLANS.map((plan) => [plan.id, plan] as const),
    ...JOEY_FALL_BULK_PLANS.map((plan) => [plan.id, plan] as const),
    ...JOEY_FALL_BULK_V2_PLANS.map((plan) => [plan.id, plan] as const),
    ...JTC27_1_PLANS.map((plan) => [plan.id, plan] as const),
    ...CODYS_SPLIT_PLANS.map((plan) => [plan.id, plan] as const),
    ...ALL_GUIDED_PLANS.map((plan) => [plan.id, plan] as const),
  ])
  templates = templates.map((template) => {
    const seed = seededById.get(template.id)
    return seed ? (clonePlans([seed])[0] ?? template) : template
  })

  templates = reorderSeededFolderPlans(templates, JTC27_1_FOLDER.id, JTC27_1_PLANS)
  templates = reorderSeededFolderPlans(templates, JOEY_C5_FOLDER.id, JOEY_C5_PLANS)
  templates = reorderSeededFolderPlans(templates, JOEY_SUMMER_PLAN2_FOLDER.id, JOEY_SUMMER_PLAN2_PLANS)
  templates = reorderSeededFolderPlans(templates, JOEY_FALL_BULK_FOLDER.id, JOEY_FALL_BULK_PLANS)
  templates = reorderSeededFolderPlans(templates, JOEY_FALL_BULK_V2_FOLDER.id, JOEY_FALL_BULK_V2_PLANS)
  templates = reorderSeededFolderPlans(templates, CODYS_SPLIT_FOLDER.id, CODYS_SPLIT_PLANS)

  return { templates, folders }
}

function loadTemplatesInitial(): TemplatesState {
  const loaded = loadJsonWithRecovery<unknown>(KEY, null, {
    legacyKeys: LIFTBIG_LEGACY_STORAGE_KEY_ALIASES.templates,
  })

  const seedTemplates = clonePlans(DEFAULT_PLANS)
  const emptyState = ensureProgramSeeds({ templates: seedTemplates, folders: [] })

  if (loaded === null) {
    saveJson(KEY, emptyState)
    return emptyState
  }

  // Backward compatibility: old shape was WorkoutTemplate[].
  if (Array.isArray(loaded)) {
    const merged = ensureProgramSeeds({ templates: loaded as WorkoutTemplate[], folders: [] })
    saveJson(KEY, merged)
    return merged
  }

  if (loaded && typeof loaded === 'object') {
    const obj = loaded as { templates?: unknown; folders?: unknown }
    const templates = Array.isArray(obj.templates) ? (obj.templates as WorkoutTemplate[]) : []
    const folders = Array.isArray(obj.folders) ? (obj.folders as TemplateFolder[]) : []

    if (templates.length > 0) {
      const merged = ensureProgramSeeds({ templates, folders })
      saveJson(KEY, merged)
      return merged
    }
  }

  saveJson(KEY, emptyState)
  return emptyState
}

export function useTemplates() {
  const initial = loadTemplatesInitial()
  const templates = ref<WorkoutTemplate[]>(initial.templates)
  const folders = ref<TemplateFolder[]>(initial.folders)

  function persist() {
    saveJson(KEY, { templates: templates.value, folders: folders.value })
  }

  function setAll(next: WorkoutTemplate[]) {
    templates.value = next
    persist()
  }

  function setFolders(next: TemplateFolder[]) {
    folders.value = next
    persist()
  }

  function assignTemplateFolder(templateId: string, folderId: string | null) {
    templates.value = templates.value.map((t) =>
      t.id === templateId
        ? {
            ...t,
            folderId,
          }
        : t,
    )
    persist()
  }

  return {
    templates,
    folders,
    persist,
    setAll,
    setFolders,
    assignTemplateFolder,
  }
}
