/** Exact validation messages from the contract. Every backend uses these strings verbatim. */
export const Messages = {
  required: 'is required',
  notNull: 'must not be null',
  mustBeString: 'must be a string',
  notEmpty: 'must not be empty',
  titleTooLong: 'must be at most 200 characters',
  descriptionTooLong: 'must be at most 2000 characters',
  priorityInvalid: 'must be one of: low, medium, high',
  mustBeBoolean: 'must be a boolean',
  dateInvalid: 'must be a valid date in YYYY-MM-DD format',
  unknownField: 'is not a recognized field',
  readOnly: 'is read-only',
  invalidUuid: 'must be a valid UUID',
  pageInvalid: 'must be an integer greater than or equal to 1',
  pageSizeInvalid: 'must be an integer between 1 and 100',
} as const;
